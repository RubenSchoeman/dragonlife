class_name ScentService
extends RefCounted
## The smell of other dragons (`Session.scents`). Server: twice a second it
## works out which dragons each dragon player smells and their moods
## (ScentRules) and sends them to that player when they changed. This
## machine: `smelled` is what the local player smells, for the HUD's
## ScentCompass. See docs/design/scent_compass.md.

## Physics ticks between two looks (twice a second).
const EVERY := 30

var session: Session
## This machine's player: net id -> ScentRules.Mood.
var smelled := {}
## This machine's player: lairs smelled whose wild dragon is too far off to
## be in the game: x, z (m) and mood each.
var lairs: Array[Vector3i] = []
## Server: how far a dragon is smelled (m; the `scent` command changes it).
var reach := ScentRules.RANGE
## Server: peer -> what was last sent.
var _sent := {}
## Server: species and stage -> its grown DragonDef (for lairs).
var _grown := {}


func _init(p_session: Session = null) -> void:
	session = p_session


## Server, every physics tick.
func server_tick(tick: int) -> void:
	if tick % EVERY != 0:
		return
	var t := Time.get_ticks_usec()
	for player: NetPlayer in session.players.values():
		var packed := pack(moods_for(player), lairs_for(player), reach)
		if _sent.get(player.peer_id, PackedInt32Array()) == packed:
			continue
		_sent[player.peer_id] = packed
		session.send_scents(player.peer_id, packed)
	PerfStats.since(&"scents", t)


## Server: forgets a player that left.
func forget(peer: int) -> void:
	_sent.erase(peer)


## Server: net id -> mood of every dragon and player `player` smells.
func moods_for(player: NetPlayer) -> Dictionary:
	var out := {}
	var d := player.dragon
	if d == null or d.vitals.dead:
		return out
	var at := d.global_position
	var near: Array[int] = []
	for id: int in session.bodies:
		var b: PlayerBody = session.bodies[id]
		if b == d or b.vitals.dead or at.distance_to(b.global_position) > reach:
			continue
		if b.owner_peer != 0:
			out[id] = ScentRules.Mood.PLAYER
		elif b is Dragon and not (b as Dragon).is_egg():
			out[id] = ScentRules.Mood.CALM
			near.append(id)
	if near.is_empty():
		return out
	var family := session.emotes.family_of(player)
	for w: WildDragon in session.wild.wild.values():
		if out.has(w.dragon.net_id):
			out[w.dragon.net_id] = _wild_mood(w, player)
	for m: Guardian in session.mothers.mothers.values():
		if m.dragon != null and out.has(m.dragon.net_id):
			out[m.dragon.net_id] = _guardian_mood(m, d)
	for g: Guardian in session.mates.mates.values():
		if g.dragon != null and out.has(g.dragon.net_id):
			out[g.dragon.net_id] = ScentRules.Mood.HOSTILE if g.brain.foe == d.net_id else ScentRules.Mood.CALM
	for id in near:
		if family.has(id):
			out[id] = ScentRules.Mood.FAMILY
	return out


func _wild_mood(w: WildDragon, player: NetPlayer) -> int:
	var d := player.dragon
	var b := w.brain
	var at_me := b.foe == d.net_id
	var stance: int = AggressionRules.Stance.IGNORE
	if session.wild.aggressive:
		var health := w.dragon.vitals.health.fraction()
		stance = AggressionRules.stance(AggressionRules.size_ratio(w.dragon.def, d.def), true, 0.0,
				NpcFight.provoked(w.npc, d), health, b.flee_health)
	var may_court := b.hears(d.net_id) and _may_court(player, w.dragon.species, w.dragon.stage)
	return ScentRules.wild_mood(at_me and (b.state == WildBrain.State.WARN or b.state == WildBrain.State.ATTACK),
			at_me and b.state == WildBrain.State.FLEE,
			b.state == WildBrain.State.COURTED and b.suitor == d.net_id, stance, may_court)


func _may_court(player: NetPlayer, species: DragonDef, stage: GrowthStageDef) -> bool:
	return CourtshipRules.can_court(player.dragon.species, player.dragon.stage, species, stage) and not session.mates.has_mate(player)


## Server: the lairs `player` smells whose wild dragon is not in the game
## (it comes within Territories.SPAWN_RADIUS): x, z, mood. The dragon rests
## there, so its marker carries on when it comes into the game.
func lairs_for(player: NetPlayer) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var d := player.dragon
	if d == null or d.vitals.dead:
		return out
	for t in session.wild.sleeping_near(d.global_position, reach):
		if d.global_position.distance_to(t.lair) > reach:
			continue
		var stance: int = AggressionRules.Stance.IGNORE
		if session.wild.aggressive:
			stance = AggressionRules.stance(AggressionRules.size_ratio(_grown_def(t), d.def), true, 0.0, false)
		out.append(Vector3i(roundi(t.lair.x), roundi(t.lair.z), ScentRules.wild_mood(false, false, false, stance, _may_court(player, t.species, t.stage))))
	out.sort()
	return out


func _grown_def(t: Territory) -> DragonDef:
	var key := "%s:%s" % [t.species.id, t.stage.id]
	if not _grown.has(key):
		_grown[key] = GrowthRules.grown_def(t.species, t.stage)
	return _grown[key]


## A mother at her species' nest: family to her own kind, else she guards it.
func _guardian_mood(m: Guardian, d: Dragon) -> int:
	if m.brain.foe == d.net_id:
		return ScentRules.Mood.HOSTILE
	return ScentRules.Mood.FAMILY if m.species.id == d.species.id else ScentRules.Mood.WARY


## The wire: the reach (m), how many dragons, net id and mood of each (ids
## sorted), then x, z and mood of each lair.
static func pack(moods: Dictionary, p_lairs: Array[Vector3i], p_reach: float) -> PackedInt32Array:
	var out := PackedInt32Array([roundi(p_reach), moods.size()])
	var ids := moods.keys()
	ids.sort()
	for id: int in ids:
		out.append(id)
		out.append(moods[id])
	for l in p_lairs:
		out.append_array([l.x, l.y, l.z])
	return out


## This machine: what the server says its player smells.
func receive(packed: PackedInt32Array) -> void:
	smelled = {}
	lairs = []
	if packed.size() < 2:
		return
	reach = packed[0]
	var lairs_at := 2 + packed[1] * 2
	for i in range(2, lairs_at, 2):
		smelled[packed[i]] = packed[i + 1]
	for i in range(lairs_at, packed.size(), 3):
		lairs.append(Vector3i(packed[i], packed[i + 1], packed[i + 2]))

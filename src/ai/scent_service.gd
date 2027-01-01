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
## Server: how far a dragon is smelled (m; the `scent` command changes it).
var reach := ScentRules.BASE_RANGE
## Server: peer -> what was last sent.
var _sent := {}


func _init(p_session: Session = null) -> void:
	session = p_session


## Server, every physics tick.
func server_tick(tick: int) -> void:
	if tick % EVERY != 0:
		return
	for player: NetPlayer in session.players.values():
		var packed := pack(moods_for(player), reach)
		if _sent.get(player.peer_id, PackedInt32Array()) == packed:
			continue
		_sent[player.peer_id] = packed
		session.send_scents(player.peer_id, packed)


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
	var may_court := b.hears(d.net_id) and CourtshipRules.can_court(d.species, d.stage, w.dragon.species, w.dragon.stage) \
			and not session.mates.has_mate(player)
	return ScentRules.wild_mood(at_me and (b.state == WildBrain.State.WARN or b.state == WildBrain.State.ATTACK),
			at_me and b.state == WildBrain.State.FLEE,
			b.state == WildBrain.State.COURTED and b.suitor == d.net_id, stance, may_court)


## A mother at her species' nest: family to her own kind, else she guards it.
func _guardian_mood(m: Guardian, d: Dragon) -> int:
	if m.brain.foe == d.net_id:
		return ScentRules.Mood.HOSTILE
	return ScentRules.Mood.FAMILY if m.species.id == d.species.id else ScentRules.Mood.WARY


## The wire: the reach (m), then net id and mood by turns (ids sorted).
static func pack(moods: Dictionary, p_reach: float) -> PackedInt32Array:
	var out := PackedInt32Array([roundi(p_reach)])
	var ids := moods.keys()
	ids.sort()
	for id: int in ids:
		out.append(id)
		out.append(moods[id])
	return out


## This machine: what the server says its player smells.
func receive(packed: PackedInt32Array) -> void:
	smelled = {}
	if packed.is_empty():
		return
	reach = packed[0]
	for i in range(1, packed.size() - 1, 2):
		smelled[packed[i]] = packed[i + 1]

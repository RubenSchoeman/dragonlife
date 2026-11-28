class_name MateService
extends GuardianService
## The players' mates (server only; `Session.mates`). A wild dragon that
## accepted a player (WildBrain state FOLLOW) settles at the player's built
## nest when it has followed the player there: it leaves the wild (its
## territory stays empty while it lives) and becomes the nest's guardian,
## an NPC adult run like a mother (GuardianService, MotherBrain with
## `resident`: it never leaves). It guards the nest against animals and
## strange dragons, fetches food for the young, sits on the eggs while its
## player is away from them (`MotherBrain.brood`), and its player and it
## cannot hurt each other. It is kept in the nest's record
## (`BuiltNest.mate`, saved in nests.json) and is in the game while a
## player is near the nest; it moves with the nest when its player builds
## a new one. Killed, it is gone and its player may court again.
## See docs/design/nesting.md, "The mate".

## Physics ticks between checks of followers and who is near (twice a second).
const CHECK_EVERY := 30
## A follower settles within this distance of its player's nest (m).
const SETTLE_RANGE := 20.0
## A mate is in the game while a player is within this distance of its
## nest and taken out when none is within the second (m): as wild dragons.
const SPAWN_RADIUS := Territories.SPAWN_RADIUS
const DESPAWN_RADIUS := Territories.DESPAWN_RADIUS

## Player name -> Guardian, the mates in the game now.
var mates := {}
## Mates settled and killed so far (tests).
var settled := 0
var deaths := 0
## Followers put down by their player (tests).
var catch_ups := 0
var _spawned := 0


func _init(p_session: Session = null) -> void:
	super(p_session)


## Server, every physics tick (after the players' dragons moved, before
## snapshots are sent).
func server_tick(tick: int) -> void:
	if session.world == null:
		return
	if tick % CHECK_EVERY == 0:
		_settle_followers()
		_check()
	var dt := 1.0 / Engine.physics_ticks_per_second
	for g: Guardian in mates.values():
		var n: BuiltNest = session.nesting.nests.get(g.nest_id)
		if n != null:
			if tick % CHECK_EVERY == 0:
				_catch_up(g, n)
			g.brain.brood = session.brood.needs_brooding(n)
			_run(g, tick, dt, needs_of(n), true)


## The mate of a player in the game now, or null.
func mate_of(owner: String) -> Guardian:
	return mates.get(owner)


## Whether a player has a mate: settled at its nest, a wild dragon that
## accepted it and follows it, or another player it shares its nest with.
func has_mate(player: NetPlayer) -> bool:
	var n := session.nesting.nest_of(player.player_name)
	if n != null and (n.has_mate() or n.has_partner()):
		return true
	for w: WildDragon in session.wild.wild.values():
		if w.brain.mate == player.dragon.net_id:
			return true
	return false


## Whether a wild territory is empty because its dragon is somebody's mate.
func claims(cell: Vector2i) -> bool:
	for n: BuiltNest in session.nesting.nests.values():
		var c: Variant = n.mate.get("cell", [])
		if c is Array and (c as Array).size() == 2 and Vector2i(int(c[0]), int(c[1])) == cell:
			return true
	return false


## {"young", "eaters", "portions"} of the dragons a mate feeds at nest `n`:
## its eggs and young (BroodService).
func needs_of(n: BuiltNest) -> Dictionary:
	return session.brood.needs_of(n)


## Writes the health of the mates in the game into their nests' records
## (before a save).
func store() -> void:
	for g: Guardian in mates.values():
		var n: BuiltNest = session.nesting.nests.get(g.nest_id)
		if n != null and n.has_mate():
			keep_health(n, g.dragon.vitals.health.value, session.world.clock.seconds)


## Takes every mate out of the game (their records stay).
func clear() -> void:
	store()
	for g: Guardian in mates.values():
		_remove(g)


## A wild dragon `w` becomes the mate of the nest `n`: it leaves the wild
## and a guardian takes its place, where it stands, with its health.
func settle(w: WildDragon, n: BuiltNest) -> Guardian:
	var d := w.dragon
	var clock := session.world.clock
	var t := w.territory
	n.mate = {"species": String(d.species.id), "elements": LineageRules.write(d.elements), "health": snappedf(d.vitals.health.value, 0.01), "seed": t.brain_seed,
			"cell": [t.cell.x, t.cell.y] if t.from_seed else [], "since_day": snappedf(clock.seconds / clock.day_length, 0.01),
			"health_at": snappedf(clock.seconds, 0.01)}
	var at := w.pilot.position
	var yaw := w.pilot.yaw
	session.wild.release(w)
	settled += 1
	session.nesting.mark_changed()
	print("[life] the wild %s dragon %d settles at %s's nest as its mate" % [d.species.id, d.net_id, n.owner])
	var g := _spawn(n, at, yaw)
	_tell(n.owner, "Your mate settles at your nest and guards it.")
	return g


## Followers that have come home with their player settle at its nest.
func _settle_followers() -> void:
	for w: WildDragon in session.wild.wild.values():
		if w.brain.mate == 0 or w.brain.state != WildBrain.State.FOLLOW or not w.pilot.on_ground():
			continue
		var player: Dragon = session.dragons.get(w.brain.mate)
		if player == null or player.owner_peer == 0:
			continue
		var n := session.nesting.nest_of(player.player_name)
		if n == null or n.has_mate() or n.has_partner():
			continue
		if Territories.flat(w.pilot.position, n.position) <= SETTLE_RANGE:
			settle(w, n)


## Server: the nest of `old` belongs to `new` now (a pair split): its mate,
## if in the game, is `new`'s.
func rename_owner(old: String, new: String) -> void:
	var g: Guardian = mates.get(old)
	if g == null:
		return
	mates.erase(old)
	g.owner = new
	g.npc.mate_of = new
	g.npc.on_death = _died_of.bind(new)
	mates[new] = g


## A player that lived on as its young (bloodline) has grown up: its
## parent, the nest's mate, is not its mate and leaves (out of the game,
## not a death; its wild territory fills again). The nest is the player's.
func _parent_leaves(n: BuiltNest) -> void:
	var g: Guardian = mates.get(n.owner)
	if g != null:
		_remove(g)
	print("[life] %s is grown: its parent, the mate of nest %d, leaves" % [n.owner, n.id])
	n.mate = {}
	session.nesting.mark_changed()
	_tell(n.owner, "You are grown: your parent leaves the nest. It is yours now; court a mate of your own.")


## Whether the player a nest's mate is a parent of (`BuiltNest.mate`
## "parent_of") is grown up and able to nest.
func _grown_up(n: BuiltNest) -> bool:
	var child := str(n.mate.get("parent_of", ""))
	if child == "":
		return false
	for player: NetPlayer in session.players.values():
		if player.player_name == child:
			return player.dragon != null and not player.dragon.is_dead() and player.dragon.stage.can_nest
	return false


## Brings in the mates of nests a player is near, takes out those nobody
## is near, follows a nest that moved, and removes a mate whose nest (or
## record) is gone.
func _check() -> void:
	var viewers: Array[Vector3] = []
	for player: NetPlayer in session.players.values():
		viewers.append(player.body.global_position)
	for owner: String in mates.keys():
		var g: Guardian = mates[owner]
		var n: BuiltNest = session.nesting.nests.get(g.nest_id)
		if n == null:
			n = session.nesting.nest_of(owner)
			if n != null and n.has_mate():
				# Its player built a new nest: it moves there.
				g.nest_id = n.id
				g.brain.move_nest(n.position)
				print("[life] %s's mate moves to the new nest" % owner)
		if n == null or not n.has_mate():
			print("[life] %s's mate leaves (no nest)" % owner)
			_remove(g)
		elif not _near(session.orders.anchor_of(n, n.mate)[0], viewers, DESPAWN_RADIUS):
			keep_health(n, g.dragon.vitals.health.value, session.world.clock.seconds)
			_remove(g)
	for n: BuiltNest in session.nesting.nests.values():
		if n.has_mate() and _grown_up(n):
			_parent_leaves(n)
		if not n.has_mate() or mates.has(n.owner):
			continue
		# Where it belongs: the nest, where it was told to stay, or by the player it follows.
		var anchor: Array = session.orders.anchor_of(n, n.mate)
		if _near(anchor[0], viewers, SPAWN_RADIUS):
			var at: Vector3 = anchor[0]
			if anchor[1]:
				var od := session.orders.owner_dragon(_follows_whom(n.mate, n))
				at = OrderRules.catch_up_spot(at, od.motion.yaw if od != null else 0.0, 0)
			_spawn(n, at + Vector3.UP * 0.5, n.yaw)


## The player a record's order follows (its giver, else the nest's owner).
static func _follows_whom(rec: Dictionary, n: BuiltNest) -> String:
	var by := OrderRules.read_by(rec)
	return by if by != "" else n.owner


## A follower left far behind its player is put down near it (OrderRules.CATCH_UP).
func _catch_up(g: Guardian, n: BuiltNest) -> void:
	if not OrderRules.follows(g.brain.order) or g.brain.state == MotherBrain.State.FIGHT:
		return
	var od := session.orders.owner_dragon(_follows_whom(n.mate, n))
	if od == null or not OrderRules.must_catch_up(g.pilot.position, od.global_position):
		return
	g.pilot.place(OrderRules.catch_up_spot(od.global_position, od.motion.yaw, 0), od.motion.yaw, false)
	g.npc.show()
	catch_ups += 1


static func _near(at: Vector3, viewers: Array[Vector3], radius: float) -> bool:
	for v in viewers:
		if Territories.flat(at, v) <= radius:
			return true
	return false


## The guardian of nest `n` from its record, standing at `at`.
func _spawn(n: BuiltNest, at: Vector3, yaw: float) -> Guardian:
	var def := DragonDef.load_by_id(StringName(str(n.mate.get("species", n.species))))
	if def == null:
		return null
	var g := Guardian.new()
	g.species = def
	g.nest_id = n.id
	g.owner = n.owner
	g.brain = MotherBrain.new(n.position, hash([int(n.mate.get("seed", 0)), _spawned]))
	g.brain.resident = true
	g.brain.set_order(OrderRules.read(n.mate), OrderRules.read_stay(n.mate), OrderRules.read_by(n.mate))
	g.pilot = NpcPilot.new(def, WorldCreatureTerrain.new(session.world))
	g.pilot.place(at, yaw, false)
	g.dragon = session.add_npc_dragon(def, "%s's mate" % n.owner, at, yaw, null, NpcDragon.KIND_MATE)
	session.set_dragon_kind(g.dragon, def, LineageRules.read(n.mate.get("elements"), def.element_id()))
	g.npc = session.npc_of(g.dragon)
	g.npc.pilot = g.pilot
	g.npc.mate_of = n.owner
	# Bound to the name, not to `g`: g holds the NPC, so an NPC holding g
	# would be a reference cycle and never be freed.
	g.npc.on_death = _died_of.bind(n.owner)
	var health := health_now(n, def, g.dragon.vitals.health.max_value, session.world.clock.seconds)
	g.dragon.vitals.health.set_value(maxf(health, 1.0))
	_show(g)
	mates[n.owner] = g
	_spawned += 1
	print("[life] %s's %s mate is at its nest (dragon %d)" % [n.owner, def.id, g.dragon.net_id])
	return g


## Writes a mate's health into nest `n`'s record with the clock time it was
## taken at (`health_now` heals it from there while it is out of the game).
static func keep_health(n: BuiltNest, health: float, now: float) -> void:
	n.mate["health"] = snappedf(health, 0.01)
	n.mate["health_at"] = snappedf(now, 0.01)


## The health of nest `n`'s mate out of the game at clock time `now`: its
## kept health, healed at its species' `health_regen` (fed, at home) for the
## clock seconds since it was kept, up to `full`. A record with no health is
## full; one with no time (older saves) has not healed.
static func health_now(n: BuiltNest, def: DragonDef, full: float, now: float) -> float:
	var kept := float(n.mate.get("health", -1.0))
	if kept < 0.0:
		return full
	if n.mate.has("health_at") and def != null:
		kept += def.health_regen * maxf(now - float(n.mate["health_at"]), 0.0)
	return minf(kept, full)


func _remove(g: Guardian) -> void:
	_put_down(g, g.dragon.carry_point())
	mates.erase(g.owner)
	session.remove_npc_dragon(g.dragon.net_id)


func _died_of(owner: String) -> void:
	var g: Guardian = mates.get(owner)
	if g == null:
		return
	# Its body is left by the Session, which removes its dragon.
	_put_down(g, g.dragon.carry_point())
	mates.erase(owner)
	deaths += 1
	var n := session.nesting.nest_of(owner)
	if n != null:
		n.mate = {}
		session.nesting.mark_changed()
	print("[life] %s's mate was killed" % owner)
	_tell(owner, "Your mate was killed. You may court again.")


## Puts a line on the HUD of the player named `owner` (and the other of its
## pair), if it is here.
func _tell(owner: String, line: String) -> void:
	session.nesting.tell_family(owner, PackedStringArray([line]))

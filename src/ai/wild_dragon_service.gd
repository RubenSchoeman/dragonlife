class_name WildDragonService
extends RefCounted
## The wild dragons of a session (server only). Territories come from the
## seed (Territories); a territory's dragon is brought in at its lair when
## a player comes near and removed when all are far away, a few at a time
## at most. Each tick it fills the senses of every wild dragon, runs its
## WildBrain and NpcPilot and copies the result to its Dragon node (others
## see it through the normal snapshots). A killed one stays dead for a
## while (remembered for this run only). Nothing here is saved.
## See docs/design/npc_dragons.md, "Wild dragons".

## Physics ticks between checks of who should be in the game (twice a second).
const CHECK_EVERY := 30
## Wild dragons from territories alive at once, at most.
const MAX_LIVE := 6
## In-game days a territory stays empty after its dragon was killed.
const DEAD_DAYS := 2.0
const NAME := "Wild dragon"

var session: Session
## False: no wild dragons (scenarios that do not want any; console `wild off`).
var enabled := true:
	set(value):
		enabled = value
		if not enabled:
			clear()
var territories: Territories
## Dragon net id -> WildDragon.
var wild := {}
## Territory cell -> dragon net id, for those from the seed.
var live_cells := {}
## Territory cell -> world clock seconds until which it stays empty (its
## dragon was killed).
var dead_until := {}
## Brought in and killed so far (tests).
var arrivals := 0
var deaths := 0
var _made := 0


func _init(p_session: Session = null) -> void:
	session = p_session


## Server, every physics tick (after the players' dragons moved, before
## snapshots are sent).
func server_tick(tick: int) -> void:
	if session.world == null:
		return
	if tick % CHECK_EVERY == 0:
		_check(_viewers())
	var dt := 1.0 / Engine.physics_ticks_per_second
	var clock := session.world.clock
	var hours := dt * clock.time_scale * 24.0 / maxf(clock.day_length, 0.001)
	for w: WildDragon in wild.values():
		_run(w, dt, hours)


## The territories of this world (made on first use).
func map() -> Territories:
	if territories == null:
		var world := session.world
		var species: Array[DragonDef] = []
		var nests: Array[Vector2] = []
		for def: DragonDef in ContentRegistry.all("dragons"):
			species.append(def)
			var site := world.nests.site_of(def)
			if site != Vector2.INF:
				nests.append(site)
		territories = Territories.new(world.shape, world.biomes, species, nests, GrowthRules.stages())
	return territories


## The wild dragon of a Dragon node, or null.
func wild_of(d: Dragon) -> WildDragon:
	return wild.get(d.net_id) if d != null else null


## The living dragon of a territory cell, or null.
func in_cell(cell: Vector2i) -> WildDragon:
	return wild.get(live_cells.get(cell, 0))


## Whether a territory is empty because its dragon was killed lately.
func is_dead(cell: Vector2i) -> bool:
	return session.world.clock.seconds < float(dead_until.get(cell, 0.0))


## Removes every wild dragon at once.
func clear() -> void:
	for w: WildDragon in wild.values():
		_remove(w)


## Puts a wild dragon at its territory's lair (server).
func spawn(t: Territory) -> WildDragon:
	var w := WildDragon.new()
	w.territory = t
	var stage := t.stage if t.stage != null else GrowthRules.adult(GrowthRules.stages())
	w.brain = WildBrain.new(t.lair, t.brain_seed, stage.can_fly)
	var yaw := wrapf(float(t.brain_seed % 6283) / 1000.0, -PI, PI)
	w.dragon = session.add_npc_dragon(t.species, NAME, t.lair, yaw, stage, NpcDragon.KIND_WILD)
	w.pilot = NpcPilot.new(w.dragon.def, WorldCreatureTerrain.new(session.world))
	w.pilot.place(t.lair, yaw, false)
	w.npc = session.npc_of(w.dragon)
	w.npc.pilot = w.pilot
	w.npc.on_death = _died.bind(w)
	w.npc.show()
	wild[w.dragon.net_id] = w
	if t.from_seed:
		live_cells[t.cell] = w.dragon.net_id
	arrivals += 1
	print("[wild] a wild %s (dragon %d)" % [t.describe(), w.dragon.net_id])
	return w


## A wild dragon with its lair on the ground at `at`, not from the seed
## (the `wild` command, scenarios).
func spawn_at(species: DragonDef, stage: GrowthStageDef, at: Vector3) -> WildDragon:
	var t := Territory.new()
	_made += 1
	t.cell = Vector2i(-1000000, _made)
	t.lair = session.combat.ground_below(at)
	t.species = species
	t.stage = stage
	t.from_seed = false
	t.brain_seed = hash([session.world.world_seed, species.id, _made])
	return spawn(t)


## Where the players' dragons are.
func _viewers() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for player: NetPlayer in session.players.values():
		out.append(player.dragon.global_position)
	return out


## Takes out the dragons nobody is near and brings in those somebody is.
func _check(viewers: Array[Vector3]) -> void:
	for w: WildDragon in wild.values():
		if Territories.is_out_of_sight(w.territory, viewers):
			_remove(w)
	if not enabled or viewers.is_empty():
		return
	for t in map().to_spawn(viewers, live_cells, MAX_LIVE - live_cells.size(), is_dead):
		spawn(t)


func _remove(w: WildDragon) -> void:
	_forget(w)
	session.remove_npc_dragon(w.dragon.net_id)


func _forget(w: WildDragon) -> void:
	wild.erase(w.dragon.net_id)
	if w.territory.from_seed:
		live_cells.erase(w.territory.cell)


## It was killed (its body is left by the Session, which removes its
## dragon): its territory stays empty for a while.
func _died(w: WildDragon) -> void:
	_forget(w)
	deaths += 1
	if w.territory.from_seed:
		var clock := session.world.clock
		dead_until[w.territory.cell] = clock.seconds + DEAD_DAYS * clock.day_length
	print("[wild] the wild %s %s (dragon %d) was killed" % [w.territory.species.id, w.territory.stage.id, w.dragon.net_id])


func _run(w: WildDragon, dt: float, hours: float) -> void:
	var s := WildSenses.new()
	s.position = w.pilot.position
	s.yaw = w.pilot.yaw
	s.on_ground = w.pilot.on_ground()
	w.brain.step(s, dt, hours)
	w.pilot.step(w.brain.target, w.brain.fly, w.brain.run, dt, w.brain.face_yaw)
	w.npc.show(w.brain.look_yaw)

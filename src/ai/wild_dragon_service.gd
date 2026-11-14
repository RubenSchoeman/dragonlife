class_name WildDragonService
extends RefCounted
## The wild dragons of a session (server only). Territories come from the
## seed (Territories); a territory's dragon is brought in at its lair when
## a player comes near and removed when all are far away, a few at a time
## at most. Each tick it fills the senses of every wild dragon, runs its
## WildBrain and NpcPilot and copies the result to its Dragon node (others
## see it through the normal snapshots), and does what the brain asks:
## strike with claw or teeth (CombatService.npc_claw, npc_bite), eat the
## corpse at its mouth (it shrinks as a player's meal does), drink. A
## killed one stays dead for a while (remembered for this run only).
## Nothing here is saved.
## See docs/design/npc_dragons.md, "Wild dragons" and "Hunting and eating".

## Physics ticks between checks of who should be in the game (twice a second).
const CHECK_EVERY := 30
## Wild dragons from territories alive at once, at most.
const MAX_LIVE := 6
## In-game days a territory stays empty after its dragon was killed.
const DEAD_DAYS := 2.0
const NAME := "Wild dragon"
## Physics ticks between looks for prey and corpses (only while it wants food).
const SENSE_EVERY := 6
## It hunts animals within this distance of itself (m) that are inside its
## territory, and keeps after one until it is this far outside it.
const PREY_RANGE := 200.0
const CHASE_SLACK := 60.0
## An animal standing in water deeper than this (m) is left alone.
const WADE_DEPTH := 0.8
## It finds corpses within this distance of itself (m), inside its territory.
const FOOD_RANGE := 150.0
## Water is looked for along this many directions from the lair (one a
## tick after it is brought in), this far out (m).
const WATER_DIRECTIONS := 16
const WATER_RANGE := 600.0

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
		_run(w, tick, dt, hours)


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


func _run(w: WildDragon, tick: int, dt: float, hours: float) -> void:
	var d := w.dragon
	var brain := w.brain
	var combat := session.combat
	var sim := session.fauna.sim
	_scan_water(w)
	if (tick + d.net_id) % SENSE_EVERY == 0:
		_look_about(w)
	var s := WildSenses.new()
	s.position = w.pilot.position
	s.yaw = w.pilot.yaw
	s.on_ground = w.pilot.on_ground()
	if w.water_scanned >= WATER_DIRECTIONS:
		s.water = w.water
	var prey := sim.get_creature(w.prey_id) if sim != null and w.prey_id != 0 else null
	if prey == null:
		w.prey_id = 0
	else:
		s.prey_id = prey.id
		s.prey_pos = prey.position
		s.prey_in_claw = combat.claw_would_hit(d, prey)
		s.prey_in_bite = combat.bite_would_reach(d, prey)
	s.claw_ready = tick >= w.npc.claw_ready_tick
	s.bite_ready = tick >= w.npc.bite_ready_tick
	var food := _food(w)
	if food != null:
		s.food_id = food.id
		s.food_pos = food.position
		s.food_stand = d.def.body_length * 0.5 + d.def.neck_length * 0.8 + food.reach_extra() * 0.7
		s.food_in_reach = _mouth_reaches(d, food)
	if brain.state == WildBrain.State.DRINK:
		var mouth := d.mouth()
		s.can_drink = FeedRules.can_drink(mouth, session.world.shape.water_depth_at(mouth.x, mouth.z))
	brain.step(s, dt, hours)
	# Strikes go from where it is seen to stand (as the senses were taken).
	if brain.claw or brain.bite:
		if brain.claw:
			combat.npc_claw(w.npc)
		else:
			combat.npc_bite(w.npc)
		if w.prey_id != 0 and sim.get_creature(w.prey_id) == null:
			# Killed: its body is the meal.
			w.prey_id = 0
			_look_about(w)
	if brain.eat and food != null:
		_eat(w, food, dt)
	if brain.drink:
		brain.watered(d.def.drink_rate * dt / maxf(d.vitals.water.max_value, 1.0))
	w.pilot.step(brain.target, brain.fly, brain.run, dt, brain.face_yaw)
	d.eating = brain.head_down
	w.npc.show(brain.look_yaw)


## The corpse it knows of, if it still lies there (not eaten up, rotted
## away or picked up), else null.
func _food(w: WildDragon) -> FoodItem:
	var item: FoodItem = session.world.items.items.get(w.food_id)
	if item == null or item.carried_by != 0:
		w.food_id = 0
		return null
	return item


## Whether the dragon's lowered mouth reaches a food item (the players' rule).
static func _mouth_reaches(d: Dragon, item: FoodItem) -> bool:
	return item.position.distance_to(d.mouth()) - item.reach_extra() <= FeedRules.FOOD_REACH


## One tick of eating: the corpse shrinks at the dragon's eating speed (as
## a player's meal does) and its hunger goes down by what it ate.
func _eat(w: WildDragon, item: FoodItem, dt: float) -> void:
	var d := w.dragon
	var share := minf(FeedRules.portions_per_tick(item.def, 0.0, d.def.eat_rate, dt) / maxf(item.portions, 0.001), item.left)
	item.left -= share
	item.version += 1
	w.brain.fed(item.def.food * share * item.portions / maxf(d.vitals.food.max_value, 1.0))
	w.eaten += item.def.food * share * item.portions
	if item.left <= 0.0001:
		session.remove_food(item.id)
		w.food_id = 0


## A few times a second, while it wants food: the corpse and the animal it
## goes for. It keeps to the ones it has while they are still there.
func _look_about(w: WildDragon) -> void:
	if not w.brain.wants_food():
		w.prey_id = 0
		w.food_id = 0
		return
	var at := w.pilot.position
	var t := w.territory
	if _food(w) == null:
		var best := FOOD_RANGE
		for item: FoodItem in session.world.items.items.values():
			if not item.is_corpse() or item.carried_by != 0 or Territories.flat(item.position, t.lair) > t.radius:
				continue
			var dist := Territories.flat(item.position, at)
			if dist < best:
				best = dist
				w.food_id = item.id
	var sim := session.fauna.sim
	if sim == null:
		return
	var prey := sim.get_creature(w.prey_id) if w.prey_id != 0 else null
	if prey != null and prey.state != Creature.State.HELD and Territories.flat(prey.position, t.lair) <= t.radius + CHASE_SLACK \
			and prey.position.y >= TerrainShape.SEA_LEVEL - WADE_DEPTH:
		return
	w.prey_id = 0
	var nearest := PREY_RANGE
	for c: Creature in sim.creatures.values():
		if c.is_fish() or c.state == Creature.State.HELD or Territories.flat(c.position, t.lair) > t.radius:
			continue
		if c.position.y < TerrainShape.SEA_LEVEL - WADE_DEPTH:
			continue  # standing in water too deep to strike it in
		var dist := Territories.flat(c.position, at)
		if dist < nearest:
			nearest = dist
			w.prey_id = c.id


## Looks for water along one more direction from the lair; after the last
## one `w.water` is its drinking place (INF: no water near).
func _scan_water(w: WildDragon) -> void:
	if w.water_scanned >= WATER_DIRECTIONS:
		return
	var lair := w.territory.lair
	var within := WATER_RANGE if w.water == Vector3.INF else Territories.flat(w.water, lair)
	var found := Territories.water_along(session.world.shape, lair, TAU * float(w.water_scanned) / WATER_DIRECTIONS, within)
	w.water_scanned += 1
	if found != Vector3.INF:
		w.water = found

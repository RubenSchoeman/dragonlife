class_name FireService
extends Node
## Wildfire, at /root/Main/Session/Fires on every machine. The server keeps
## the FireField: a fire breath (AbilityService) sets the ground it hits and
## the plants in its cone alight, plants pass the fire on, water puts it
## out. Four times a second everything touching a fire (animals, humans,
## dragons, human players, corpses, farm timber) is hurt and set burning.
## Clients get the fire list (and the burnt plants) near them when it
## changes, and draw it (FireView). Not saved. See docs/design/abilities.md,
## "Wildfire".

## Physics ticks between steps and damage passes (4 a second at 60).
const STEP_EVERY := 15
## Farm timber burns once a second (every this many steps).
const WOOD_EVERY := 4
## Physics ticks between sends to clients (when the fires changed), and
## between full resends (a player who moved into range of a fire).
const SEND_EVERY := 30
const RESEND_EVERY := 300
## Physics ticks between scar sends (when the scars changed) and full scar
## resends (a player who moved).
const SCAR_SEND_EVERY := 120
const SCAR_RESEND_EVERY := 1800
## Fires and burnt plants within this of a player are sent (m).
const SEND_RANGE := 800.0
## A falling rock's plant search reaches this past its radius (m).
const KNOCK_SLACK := 3.0
## Breath ground test: step along the cone's middle (m).
const RAY_STEP := 1.0

var session: Session
## Server: the fires.
var field: FireField
## Null on a machine without a screen.
var view: FireView
var _finder: FloraFinder
var _world: World
var _wood: AbilityDef
var _wind: WindField
var _patch_noise: ZN_FastNoiseLite
var _scar_view_version := -1
var _steps := 0
var _view_version := -1
## Server: peer -> field version it was last sent.
var _sent := {}
## Server: peer -> scar version it was last sent.
var _scars_sent := {}


func _init(p_session: Session = null) -> void:
	session = p_session


## Called by the Session once the world exists.
func start(world: World) -> void:
	_world = world
	if session.is_server():
		field = FireField.new()
		field.rng.seed = world.world_seed
		_finder = FloraFinder.new(world.shape, world.biomes, world.flora,
				func(d: FloraDef) -> bool: return d.flammability > 0.0, world.edits.edit_log)
		_finder.castles = world.castle_sites()
		_finder.trees = world.ancient_trees()
		_finder.farms = world.farm_sites()
		_finder.roads = world.road_net()
		_finder.hidden = field.burnt
		field.find_plants = _finder.within
		field.day_length = world.clock.day_length
		field.ground_at = _ground_at
		field.grass_fuel = _grass_fuel
		field.rain_at = func(p: Vector3) -> float: return WetRules.rain_at(_world, p)
		_wind = WindField.new(world.world_seed)
		_patch_noise = GrassRules.patch_noise(world.world_seed)
		# Burnt plants are gone for eating, climbing and knocking sticks off.
		for f: FloraFinder in [session.plants, session.combat.trees, session.combat.givers]:
			if f != null:
				f.hidden = field.burnt
		_wood = AbilityDef.new()
		_wood.id = &"wildfire"
		_wood.wood_ratio = 1.0
		_wood.splash_radius = FireRules.GROUND_RADIUS
	if World.has_visuals():
		view = FireView.new(session)
		view.name = "FireView"
		world.add_child(view)


## Every physics tick (all machines), after the abilities.
func tick() -> void:
	if field == null:
		return
	var t := session.tick
	if t % STEP_EVERY == 0:
		var dt := float(STEP_EVERY) / Engine.physics_ticks_per_second
		var now := session.server_seconds()
		field.wind = _wind.at(now)
		field.step(now, dt, _world.clock.seconds)
		_steps += 1
		if not field.fires.is_empty():
			_hurt(now, dt, _steps % WOOD_EVERY == 0)
		if view != null and field.version != _view_version:
			_view_version = field.version
			view.set_state(_records(Vector3.INF, now), _burnt_records(Vector3.INF))
		if view != null and field.scar_version != _scar_view_version:
			_scar_view_version = field.scar_version
			view.set_scars(field.scar_records(), field.scar_life())
	if t % SEND_EVERY == 0:
		_send(t % RESEND_EVERY == 0)
	if t % SCAR_SEND_EVERY == 0:
		_send_scars(t % SCAR_RESEND_EVERY == 0)


# --- Server -------------------------------------------------------------------

## One breath hit pass of `d` (server): the ground where the cone's middle
## (or else its lower edge) meets it catches, and flammable plants in the cone may catch.
## A watering breath (a water jet) puts out the fires in its cone instead.
func breath(d: Dragon, ab: AbilityDef, origin: Vector3, dir: Vector3) -> void:
	if field == null or (field.fires.is_empty() and ab.plant_effect != &"burn"):
		return
	if ab.plant_effect == &"water":
		for f: FireSpot in field.fires.values():
			var at := f.position + Vector3.UP * minf(f.height * 0.5, 2.0)
			if AbilityRules.in_cone(ab, origin, dir, at, f.radius + 0.5):
				field.put_out(f)
		return
	if ab.plant_effect != &"burn":
		return
	var now := session.server_seconds()
	var blaze := field.blaze_for(d.net_id)
	var hit := ground_hit(origin, dir, ab.reach)
	if hit == Vector3.INF:
		# Aimed level: the flames along the cone's lower edge may lick the ground.
		var up := (Vector3.UP - dir * dir.dot(Vector3.UP))
		if up.length_squared() > 0.01:
			var low := (dir * cos(ab.cone_angle) - up.normalized() * sin(ab.cone_angle)).normalized()
			hit = ground_hit(origin, low, ab.reach)
	if hit != Vector3.INF and _world.shape.water_depth_at(hit.x, hit.z) <= 0.0:
		field.light_ground(hit, now, blaze)
	for plant in _finder.within(origin, ab.reach + 2.0, true):
		var def: FloraDef = plant["def"]
		var scale := float(plant["scale"])
		var at := FireRules.breath_target(def, scale, plant["position"], origin, dir)
		if not AbilityRules.in_cone(ab, origin, dir, at, minf(FireRules.plant_radius(def, scale) + 0.4 * scale, FireRules.BREATH_WIDEST)):
			continue
		if field.rng.randf() < FireRules.BREATH_LIGHT * def.flammability:
			field.light_plant(plant, now, blaze)


## Water at `at` (a water jet landing, server): puts out fires within `radius`.
func douse(at: Vector3, radius: float) -> int:
	return field.douse(at, radius) if field != null else 0


## Where a ray from `origin` along `dir` first meets the ground within
## `reach` (m), or Vector3.INF.
func ground_hit(origin: Vector3, dir: Vector3, reach: float) -> Vector3:
	var prev := origin
	var steps := ceili(reach / RAY_STEP)
	for i in range(1, steps + 1):
		var p := origin + dir * minf(i * RAY_STEP, reach)
		if _world.terrain_sdf(p) < 0.0:
			return AbilityRules.landing_point(prev, p, _world.terrain_sdf)
		prev = p
	return Vector3.INF


## Lights a fire for the console (server): the ground at `at`, or the
## flammable plant nearest it within `reach` when `plant` is set. A new
## blaze each time. Returns the fire or null.
func light_at(at: Vector3, plant: bool, reach := 6.0) -> FireSpot:
	if field == null:
		return null
	var blaze := field.new_blaze(0)
	var now := session.server_seconds()
	var s: FireSpot = null
	if plant:
		var best := {}
		var best_d := INF
		for p in _finder.within(at, reach):
			var dd := (p["position"] as Vector3).distance_to(at)
			if dd < best_d and not field.is_burning(p["key"]):
				best_d = dd
				best = p
		if not best.is_empty():
			s = field.light_plant(best, now, blaze)
	else:
		s = field.light_ground(at, now, blaze)
	if s == null and blazes_empty(blaze):
		field.blazes.erase(blaze)
	return s


func blazes_empty(blaze: int) -> bool:
	var info: Dictionary = field.blazes.get(blaze, {})
	return info.is_empty() or int(info["live"]) <= 0


## A rock landing at `at` (server): the plants it lands on fall (those
## that burn: rocks and crystals stand) — within `radius` of their trunk
## and no higher than their top. Returns how many fell.
func knock(at: Vector3, radius: float) -> int:
	if field == null:
		return 0
	var n := 0
	var now := session.server_seconds()
	for p in _finder.within(at, radius + KNOCK_SLACK):
		var def: FloraDef = p["def"]
		var foot: Vector3 = p["position"]
		var scale := float(p["scale"])
		var top := foot.y + (def.trunk_height if def.climbable else 2.0) * scale + 1.0
		if Vector2(foot.x - at.x, foot.z - at.z).length() > radius + 0.5 * scale or at.y < foot.y - 1.5 or at.y > top:
			continue
		if field.knock(p, now):
			n += 1
	return n


## Lightning comes down at `at` (server; `by` the dragon's net id): the
## ground there catches (not on water) and the nearest flammable plant
## within `reach` (a tree before a bush) is struck alight. Returns how many
## fires it lit (0, 1 or 2).
func strike(at: Vector3, reach: float, by := 0) -> int:
	if field == null:
		return 0
	var now := session.server_seconds()
	var blaze := field.blaze_for(by)
	var n := 0
	if _world.shape.water_depth_at(at.x, at.z) <= 0.0 and field.light_ground(at, now, blaze) != null:
		n += 1
	var best := {}
	var best_score := INF
	for p in _finder.within(at, reach):
		if field.is_burning(p["key"]):
			continue
		var score := (p["position"] as Vector3).distance_to(at) + (0.0 if (p["def"] as FloraDef).climbable else reach)
		if score < best_score:
			best_score = score
			best = p
	if not best.is_empty() and field.light_plant(best, now, blaze) != null:
		n += 1
	_count_strike(n)
	return n


## A lava pool laid at `at` (server): the flammable plants within `radius`
## catch fire (up to the blaze's limit). Returns how many caught.
func light_round(at: Vector3, radius: float, by := 0) -> int:
	if field == null or radius <= 0.0:
		return 0
	var now := session.server_seconds()
	var blaze := field.blaze_for(by)
	var n := 0
	for p in _finder.within(at, radius):
		if Vector2((p["position"] as Vector3).x - at.x, (p["position"] as Vector3).z - at.z).length() > radius:
			continue
		if field.light_plant(p, now, blaze) != null:
			n += 1
	return n


func _count_strike(lit: int) -> void:
	field.stats["strikes"] = int(field.stats.get("strikes", 0)) + 1
	field.stats["struck_fires"] = int(field.stats.get("struck_fires", 0)) + lit


## The ground at (x, z) (the formula's surface), INF on water: where grass
## fire may creep (server).
func _ground_at(x: float, z: float) -> Vector3:
	if _world.shape.water_depth_at(x, z) > 0.0:
		return Vector3.INF
	return Vector3(x, _world.shape.height_at(x, z), z)


## The grass at `p` (0..1; server): its biome's cover, none on dug ground.
func _grass_fuel(p: Vector3) -> float:
	var d := GrassRules.point_density(_world.biome_at(p.x, p.z), _patch_noise, p.x, p.z, p.y)
	if d > 0.0 and _world.edits != null and _world.edits.edit_log.is_dug(p + Vector3.UP * 0.5):
		return 0.0
	return d


## Flammable plants within `radius` of `at` (server; tests, console).
func plants_near(at: Vector3, radius: float) -> Array[Dictionary]:
	return _finder.within(at, radius) if _finder != null else []


## A damage pass (server): `dt` seconds of fire on everything touching one.
func _hurt(now: float, dt: float, wood: bool) -> void:
	var sim := session.fauna.sim
	if sim != null:
		for c: Creature in sim.creatures.values():
			if c.state == Creature.State.HELD or c.health <= 0.0:
				continue
			var s := field.touching(CombatRules.centre(c), minf(CombatRules.radius(c), FireRules.TARGET_SLACK), now)
			if s == null:
				continue
			var killer := -field.starter_of(s)
			c.effects.ignite(FireRules.AFTER_BURN_DPS, FireRules.AFTER_BURN_SECONDS, killer, s.position)
			c.scared = maxf(c.scared, 3.0)
			c.think_in = minf(c.think_in, 0.0)
			session.fauna.damage(c.id, FireRules.contact_damage(dt), killer, true, s.position)
			_count("creature_hits")
	for d: Dragon in session.dragons.values():
		if d.vitals.dead or d.is_egg():
			continue
		# Its feet are what stand in a fire (the body ball is high on its legs).
		var s := field.touching(d.global_position + Vector3.UP * 0.5,
				minf(CombatRules.dragon_radius(d.def), FireRules.TARGET_SLACK), now)
		if s == null:
			continue
		var starter := field.starter_of(s)
		var by: Dragon = session.dragons.get(starter) if starter != d.net_id else null
		var resist := d.def.fire_resist
		var lost := session.combat.hurt_dragon(d, FireRules.contact_damage(dt, resist), by)
		var fx := _effects_of(d)
		if fx != null and lost > 0.0:  # PvP off: a player's fire spares it, after-burn too
			fx.ignite(FireRules.AFTER_BURN_DPS * (1.0 - resist), FireRules.AFTER_BURN_SECONDS, -starter, s.position)
		_count("dragon_hits")
	for b: PlayerBody in session.bodies.values():
		var h := b as HumanBody
		if h == null or h.vitals.dead:
			continue
		var s := field.touching(h.hit_centre(), minf(h.hit_radius(), FireRules.TARGET_SLACK), now)
		if s == null:
			continue
		var starter := field.starter_of(s)
		var lost := session.combat.hurt_body(h, FireRules.contact_damage(dt), Vector3.INF, session.dragons.get(starter))
		var player: NetPlayer = session.players.get(h.owner_peer)
		if player != null and lost > 0.0:
			player.effects.ignite(FireRules.AFTER_BURN_DPS, FireRules.AFTER_BURN_SECONDS, -starter, s.position)
		_count("human_hits")
	for item: FoodItem in session.world.items.items.values():
		if item.is_corpse() and field.touching(item.position + Vector3.UP * 0.3, 0.5 * item.scale, now) != null:
			if AbilityRules.cook(item):
				_count("corpses_cooked")
	if wood:
		for s: FireSpot in field.fires.values():
			if FireRules.is_hot(s, now) and session.farm_buildings.shot(_wood, s.position, FireRules.CONTACT_DPS) > 0:
				_count("wood_hits")


## The burning a dragon carries: a player's on its NetPlayer, an NPC's on
## its record, else null.
func _effects_of(d: Dragon) -> StatusEffects:
	var npc := session.npc_of(d)
	if npc != null:
		return npc.effects
	var player: NetPlayer = session.players.get(d.owner_peer)
	if player != null and player.dragon == d:
		return player.effects
	return null


func _count(what: String) -> void:
	field.stats[what] = int(field.stats.get(what, 0)) + 1


## Fires within SEND_RANGE of `near` (INF: all), as records.
func _records(near: Vector3, now: float) -> Array:
	var out := []
	for s: FireSpot in field.fires.values():
		if near == Vector3.INF or _in_range(s.position, near):
			out.append(s.to_record(now))
	return out


## Gone plants within SEND_RANGE of `near` (INF: all): [foot, scale, flora
## id, knocked down].
func _burnt_records(near: Vector3) -> Array:
	var out := []
	for key: String in field.burnt:
		var b: Array = field.burnt[key]
		if near == Vector3.INF or _in_range(b[0], near):
			out.append([b[0], b[1], String(b[2]), bool(b[4]) if b.size() > 4 else false])
	return out


static func _in_range(p: Vector3, near: Vector3) -> bool:
	return Vector2(p.x - near.x, p.z - near.z).length_squared() <= SEND_RANGE * SEND_RANGE


## Sends each remote player the fires near it when they changed (or on a
## full resend, when there are any).
func _send(full: bool) -> void:
	if session.config.mode == NetConfig.Mode.SINGLEPLAYER or not _connected():
		return
	var now := session.server_seconds()
	for player: NetPlayer in session.players.values():
		if player.body.simulated:
			continue
		var last: int = _sent.get(player.peer_id, -1)
		if last == field.version and not (full and (not field.fires.is_empty() or not field.burnt.is_empty())):
			continue
		_sent[player.peer_id] = field.version
		var at := player.body.global_position
		fire_sync.rpc_id(player.peer_id, _records(at, now), _burnt_records(at))


## Sends each remote player the scars near it when they changed (or on a
## full resend, when there are any).
func _send_scars(full: bool) -> void:
	if session.config.mode == NetConfig.Mode.SINGLEPLAYER or not _connected():
		return
	for player: NetPlayer in session.players.values():
		if player.body.simulated:
			continue
		var last: int = _scars_sent.get(player.peer_id, -1)
		if last == field.scar_version and not (full and not field.scars.is_empty()):
			continue
		_scars_sent[player.peer_id] = field.scar_version
		scar_sync.rpc_id(player.peer_id, field.scar_records(player.body.global_position, SEND_RANGE), field.scar_life())


## Server: forget a player who left.
func forget_peer(peer: int) -> void:
	_sent.erase(peer)
	_scars_sent.erase(peer)


func _connected() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## Client: the fires near this player and the burnt plants.
@rpc("authority", "call_remote", "reliable")
func fire_sync(records: Array, burnt: Array) -> void:
	if view != null:
		view.set_state(records, burnt)


## Client: the charred ground near this player (x, z, radius, game seconds
## it burnt; four floats each) and how long a scar lasts (game seconds).
@rpc("authority", "call_remote", "reliable")
func scar_sync(records: PackedFloat32Array, life: float) -> void:
	if view != null:
		view.set_scars(records, life)

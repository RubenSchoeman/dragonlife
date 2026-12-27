class_name FireField
extends RefCounted
## Every fire burning in the world, and the plants burnt down. Plain rules
## (server): fires are lit by a fire breath (ground where it hits, plants in
## its cone), plants pass their fire on to flammable neighbours, each blaze
## lights at most `max_blaze` plants, everything goes out after a while and
## burnt plants grow back. Fires are filed in a spatial hash so "is this
## body in a fire?" is one lookup. See docs/design/abilities.md, "Wildfire".

## Fire id -> FireSpot.
var fires := {}
## Plants that are gone for now: plant key -> [foot, scale, flora id,
## game seconds (WorldClock) it grows back, knocked down (a rock spit; else
## burnt)].
## Also the "hidden" set of the server's plant finders.
var burnt := {}
## Blaze id -> {"starter": net id of the dragon that lit it (0: none),
## "lit": plants it has lit, "grass": grass patches it has burnt, "live":
## fires of it still burning}.
var blazes := {}
## Charred ground: scar id -> [x, z, radius, game seconds it burnt]. Black,
## then fading and the grass growing back over `scar_life()`.
var scars := {}
## Bumped when a scar is added or fades away (clients repaint the char).
var scar_version := 0
## Limits and ratios (the `fire` console command sets them).
var max_blaze := FireRules.MAX_BLAZE
var max_fires := FireRules.MAX_FIRES
var max_burnt := FireRules.MAX_BURNT
var max_grass := FireRules.MAX_BLAZE_GRASS
var max_scars := FireRules.MAX_SCARS
## Real seconds per in-game day (WorldClock.day_length): regrowth is in days.
var day_length := WorldClock.DEFAULT_DAY_LENGTH
## Game seconds now (WorldClock.seconds), set by step().
var game_now := 0.0
## The wind over the fire (x, z; length 0..1): grass fire runs with it.
var wind := Vector2.ZERO
## Times every chance to light a plant (0 = fire never spreads).
var spread_ratio := 1.0
## Times how long every fire burns.
var burn_ratio := 1.0
## Bumped on every change a client draws (fires lit or out, plants burnt or
## grown back).
var version := 0
## (point, radius) -> Array[Dictionary] of flammable plants near it, as
## FloraFinder.within. Empty: no plants catch.
var find_plants := Callable()
## (point) -> bool: true where no fire may catch (a wet or frozen ground
## patch, PatchField.blocks_fire). Empty: fire catches anywhere.
var blocked := Callable()
## (x, z) -> Vector3: the ground there, or Vector3.INF on water. Empty: grass
## fire does not creep.
var ground_at := Callable()
## (point) -> float: the grass there, 0..1 of a full cover. Empty: no grass.
var grass_fuel := Callable()
## (point) -> float: how hard it rains there, 0..1. Empty: never.
var rain_at := Callable()
var rng := RandomNumberGenerator.new()
## Counts for tests and the `fire` command: "ground", "plants" (lit by a
## breath or the console), "spread", "grass" (grass caught from burning
## ground), "burnt", "doused", "rained_out", "refused" (a blaze or the whole
## field at its limit).
var stats := {}

var _hash := {}  # Vector2i -> Array[int] of fire ids
var _plant_fire := {}  # plant key -> fire id
var _starter_blaze := {}  # starter net id -> its live blaze
var _next_id := 1
var _next_blaze := 1
var _spread_wait := 0.0
var _next_regrow := INF
var _scar_cells := {}  # Vector2i (SCAR_CELL) -> Array[int] of scar ids
var _next_scar := 1
var _next_fade := INF


## The blaze `starter` (a dragon's net id) feeds: its live one, or a new one.
func blaze_for(starter: int) -> int:
	var b: int = _starter_blaze.get(starter, 0)
	if b != 0 and blazes.has(b):
		return b
	b = new_blaze(starter)
	_starter_blaze[starter] = b
	return b


## A new blaze (the console starts one per fire it lights).
func new_blaze(starter: int = 0) -> int:
	var b := _next_blaze
	_next_blaze += 1
	blazes[b] = {"starter": starter, "lit": 0, "grass": 0, "live": 0}
	return b


## Sets the ground at `at` alight for blaze `blaze`, or feeds burning ground
## already within MERGE_DISTANCE (it burns longer). `grass`: the fire crept
## there through grass (shorter, lower, counted against the blaze's grass
## limit, never merged). The ground is charred. Returns the fire, or null at
## the limit.
func light_ground(at: Vector3, now: float, blaze: int, grass := false) -> FireSpot:
	if not grass:
		for id: int in _ids_near(at):
			var g: FireSpot = fires[id]
			if not g.is_plant() and g.position.distance_to(at) <= FireRules.MERGE_DISTANCE:
				g.ends = maxf(g.ends, now + FireRules.GROUND_SECONDS * burn_ratio)
				return g
	if fires.size() >= max_fires or not blazes.has(blaze):
		_count("refused")
		return null
	var info: Dictionary = blazes[blaze]
	if grass and int(info.get("grass", 0)) >= max_grass:
		_count("refused")
		return null
	if _blocked(at):
		_count("blocked")
		return null
	var s := FireSpot.new()
	s.kind = FireSpot.GROUND
	s.position = at
	s.fuel = float(grass_fuel.call(at)) if grass_fuel.is_valid() else 0.0
	if grass:
		s.height = FireRules.GRASS_HEIGHT
		s.ends = now + FireRules.GRASS_SECONDS * burn_ratio
		info["grass"] = int(info.get("grass", 0)) + 1
	else:
		s.ends = now + FireRules.GROUND_SECONDS * burn_ratio
	if find_plants.is_valid():
		s.neighbours = _sorted(find_plants.call(at, s.radius + 2.5), at)
	_add(s, now, blaze)
	add_scar(at, FireRules.SCAR_GROUND)
	_count("grass" if grass else "ground")
	return s


## Sets a plant ({"key", "def", "position", "scale"}, as FloraFinder) alight
## for blaze `blaze`. Returns the fire, or null: not flammable, burning or
## burnt already, or the blaze or the field at its limit.
func light_plant(plant: Dictionary, now: float, blaze: int, spread := false) -> FireSpot:
	var key: String = plant["key"]
	var def: FloraDef = plant["def"]
	if def == null or def.flammability <= 0.0 or _plant_fire.has(key) or burnt.has(key) or not blazes.has(blaze):
		return null
	var info: Dictionary = blazes[blaze]
	if int(info["lit"]) >= max_blaze or fires.size() >= max_fires:
		_count("refused")
		return null
	if _blocked(plant["position"]):
		_count("blocked")
		return null
	var scale := float(plant["scale"])
	var s := FireSpot.new()
	s.kind = FireSpot.PLANT
	s.position = plant["position"]
	s.plant_key = key
	s.flora_id = def.id
	s.scale = scale
	s.radius = FireRules.plant_radius(def, scale)
	s.height = FireRules.plant_height(def, scale)
	s.ends = now + def.burn_seconds * burn_ratio
	if find_plants.is_valid():
		var near := _sorted(find_plants.call(s.position, FireRules.spread_reach(scale)), s.position)
		for p in near:
			if p["key"] != key:
				s.neighbours.append(p)
	info["lit"] = int(info["lit"]) + 1
	_plant_fire[key] = 0
	_add(s, now, blaze)
	_plant_fire[key] = s.id
	_count("spread" if spread else "plants")
	return s


## True while plant `key` burns.
func is_burning(key: String) -> bool:
	return _plant_fire.has(key)


## Puts out every fire within `radius` of `at` (water). A doused plant is not
## burnt. Returns how many went out.
func douse(at: Vector3, radius: float) -> int:
	var out := 0
	for s: FireSpot in fires.values():
		var dx := s.position.x - at.x
		var dz := s.position.z - at.z
		if dx * dx + dz * dz <= (radius + s.radius) * (radius + s.radius) and absf(s.position.y - at.y) <= radius + s.height:
			_remove(s, false, 0.0)
			out += 1
	if out > 0:
		stats["doused"] = int(stats.get("doused", 0)) + out
	return out


## Knocks plant `plant` (a FloraFinder dict) down at server time `now` (a
## rock spit, Phase 31): gone for KNOCKED_DAYS in-game days, drawn lying; a
## fire on it goes out. False when it is gone already.
func knock(plant: Dictionary, now: float) -> bool:
	var key: String = plant["key"]
	var def: FloraDef = plant["def"]
	if def == null or burnt.has(key):
		return false
	if _plant_fire.has(key):
		var s: FireSpot = fires.get(_plant_fire[key])
		if s != null:
			_remove(s, false, now)
	var at := game_now + FireRules.KNOCKED_DAYS * day_length
	burnt[key] = [plant["position"], float(plant["scale"]), def.id, at, true]
	_next_regrow = minf(_next_regrow, at)
	_count("knocked")
	if burnt.size() > max_burnt:
		_drop_oldest_burnt()
	version += 1
	return true


## Puts fire `s` out (water); a plant is not burnt.
func put_out(s: FireSpot) -> void:
	if fires.has(s.id):
		_remove(s, false, 0.0)
		_count("doused")


## Puts out every fire and grows every burnt plant back (console).
func clear() -> void:
	for s: FireSpot in fires.values():
		_remove(s, false, 0.0)
	burnt.clear()
	_next_regrow = INF
	scars.clear()
	_scar_cells.clear()
	_next_fade = INF
	scar_version += 1
	version += 1


## Advances `dt` seconds to server time `now` (and game time `p_game_now`,
## WorldClock seconds; NAN: the same as `now`): fires go out (plants become
## burnt), rain puts some out, burning plants and ground light their
## neighbours and the grass round them, burnt plants grow back and scars fade.
func step(now: float, dt: float, p_game_now: float = NAN) -> void:
	game_now = now if is_nan(p_game_now) else p_game_now
	for s: FireSpot in fires.values():
		if now >= s.ends:
			_remove(s, s.is_plant(), now)
	_spread_wait -= dt
	if _spread_wait <= 0.0:
		_spread_wait += FireRules.SPREAD_EVERY
		for s: FireSpot in fires.values():
			var rain := float(rain_at.call(s.position + Vector3.UP)) if rain_at.is_valid() else 0.0
			if rain >= FireRules.RAIN_MIN and rng.randf() < FireRules.rain_douse_chance(rain, FireRules.SPREAD_EVERY):
				_remove(s, false, now)
				_count("rained_out")
				continue
			if spread_ratio > 0.0:
				_spread(s, now, FireRules.SPREAD_EVERY, rain)
	if game_now >= _next_regrow:
		_regrow(game_now)
	if game_now >= _next_fade:
		_fade_scars()


## The hot fire touching a body of radius `r` (≤ TARGET_SLACK) centred at
## `point`, or null.
func touching(point: Vector3, r: float, now: float) -> FireSpot:
	var ids: Array = _hash.get(FireRules.cell_of(point), [])
	for id: int in ids:
		var s: FireSpot = fires[id]
		if FireRules.is_hot(s, now) and FireRules.touches(s, point, r):
			return s
	return null


## The dragon that lit fire `s`'s blaze (its net id), 0 if none.
func starter_of(s: FireSpot) -> int:
	var info: Dictionary = blazes.get(s.blaze, {})
	return int(info.get("starter", 0))


## Plants burning right now.
func burning_plants() -> int:
	return _plant_fire.size()


func describe() -> String:
	return "%d fires (%d plants, %d ground), %d burnt plants, %d scars, %d blazes; limits: %d plants and %d grass patches a blaze, %d fires; spread x%.2f, burn x%.2f; %s" % [
			fires.size(), _plant_fire.size(), fires.size() - _plant_fire.size(), burnt.size(), scars.size(), blazes.size(),
			max_blaze, max_grass, max_fires, spread_ratio, burn_ratio, str(stats)]


# --- Inside -------------------------------------------------------------------

func _spread(s: FireSpot, now: float, dt: float, rain := 0.0) -> void:
	if s.is_plant():
		if not s.lit_grass and now - s.started >= FireRules.PLANT_LIGHTS_GRASS:
			s.lit_grass = true
			_light_grass_at(s, Vector2(s.position.x, s.position.z), now)
	elif s.fuel >= FireRules.GRASS_MIN_FUEL and now - s.started >= FireRules.GRASS_SPREAD_DELAY:
		_creep(s, now, dt, rain)
	if s.neighbours.is_empty():
		return
	var per_second := FireRules.SPREAD_PER_SECOND * (1.0 - rain)
	var reach := FireRules.spread_reach(s.scale)
	if s.is_plant():
		if now - s.started < FireRules.SPREAD_DELAY:
			return
	else:
		per_second = FireRules.GROUND_LIGHT_PER_SECOND * (1.0 - rain)
		reach = s.radius + 2.5
	var info: Dictionary = blazes.get(s.blaze, {})
	if info.is_empty() or int(info["lit"]) >= max_blaze:
		return
	var kept: Array[Dictionary] = []
	for p in s.neighbours:
		var key: String = p["key"]
		if _plant_fire.has(key) or burnt.has(key):
			continue  # caught already: no need to look again
		kept.append(p)
		var def: FloraDef = p["def"]
		var dist := Vector2(s.position.x - p["position"].x, s.position.z - p["position"].z).length() \
				- 0.5 * float(p["scale"])
		var engulfed := not s.is_plant() and dist <= s.radius + FireRules.GROUND_ENGULF and FireRules.is_hot(s, now)
		if engulfed or rng.randf() < FireRules.light_chance(per_second, def.flammability, dist, reach, dt, spread_ratio):
			light_plant(p, now, s.blaze, true)
	s.neighbours = kept


func _add(s: FireSpot, now: float, blaze: int) -> void:
	s.id = _next_id
	_next_id += 1
	s.started = now
	s.blaze = blaze
	fires[s.id] = s
	var info: Dictionary = blazes[blaze]
	info["live"] = int(info["live"]) + 1
	var reach := s.radius + FireRules.TARGET_SLACK
	var lo := FireRules.cell_of(s.position - Vector3(reach, 0.0, reach))
	var hi := FireRules.cell_of(s.position + Vector3(reach, 0.0, reach))
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var c := Vector2i(x, z)
			s.cells.append(c)
			if not _hash.has(c):
				_hash[c] = []
			(_hash[c] as Array).append(s.id)
	version += 1


## Takes fire `s` out; `burn`: its plant is burnt down (grows back later).
func _remove(s: FireSpot, burn: bool, now: float) -> void:
	if not fires.has(s.id):
		return
	fires.erase(s.id)
	for c in s.cells:
		var ids: Array = _hash.get(c, [])
		ids.erase(s.id)
		if ids.is_empty():
			_hash.erase(c)
	if s.is_plant():
		_plant_fire.erase(s.plant_key)
		if burn:
			var at := game_now + FireRules.BURNT_DAYS * day_length
			burnt[s.plant_key] = [s.position, s.scale, s.flora_id, at, false]
			add_scar(s.position, s.radius * 1.3 + 0.5)
			_next_regrow = minf(_next_regrow, at)
			_count("burnt")
			if burnt.size() > max_burnt:
				_drop_oldest_burnt()
	var info: Dictionary = blazes.get(s.blaze, {})
	if not info.is_empty():
		info["live"] = int(info["live"]) - 1
		if int(info["live"]) <= 0:
			blazes.erase(s.blaze)
			if _starter_blaze.get(info["starter"], 0) == s.blaze:
				_starter_blaze.erase(info["starter"])
	version += 1


func _regrow(now: float) -> void:
	_next_regrow = INF
	for key: String in burnt.keys():
		var at := float(burnt[key][3])
		if at <= now:
			burnt.erase(key)
			version += 1
		else:
			_next_regrow = minf(_next_regrow, at)


func _drop_oldest_burnt() -> void:
	var oldest := ""
	var t := INF
	for key: String in burnt:
		if float(burnt[key][3]) < t:
			t = float(burnt[key][3])
			oldest = key
	burnt.erase(oldest)


## Burning ground `s` may light the grass one step away (a random way, the
## wind making its own way likelier).
func _creep(s: FireSpot, now: float, dt: float, rain: float) -> void:
	if not ground_at.is_valid():
		return
	var info: Dictionary = blazes.get(s.blaze, {})
	if info.is_empty() or int(info.get("grass", 0)) >= max_grass:
		return
	var a := rng.randf() * TAU
	var dir := Vector2(cos(a), sin(a))
	var step := FireRules.GRASS_STEP * rng.randf_range(0.85, 1.15)
	var along := dir.dot(wind)
	var to := Vector2(s.position.x, s.position.z) + dir * step
	var fuel := float(grass_fuel.call(Vector3(to.x, s.position.y, to.y))) if grass_fuel.is_valid() else 0.0
	if rng.randf() >= FireRules.grass_chance(fuel, rain, along, dt, spread_ratio):
		return
	_light_grass_at(s, to, now)


## Lights the grass at (x, z) for fire `s`'s blaze when there is grass that
## has not burnt, no fire right there, and no cliff between.
func _light_grass_at(s: FireSpot, at: Vector2, now: float) -> FireSpot:
	if not ground_at.is_valid():
		return null
	var g: Vector3 = ground_at.call(at.x, at.y)
	if g == Vector3.INF or absf(g.y - s.position.y) > FireRules.GRASS_MAX_RISE + s.height * 0.5:
		return null
	if not grass_fuel.is_valid() or float(grass_fuel.call(g)) < FireRules.GRASS_MIN_FUEL:
		return null
	if is_scorched(g):
		return null
	for id: int in _ids_near(g):
		var o: FireSpot = fires[id]
		if not o.is_plant() and o.position.distance_squared_to(g) < FireRules.GRASS_STEP * FireRules.GRASS_STEP * 0.5:
			return null
	return light_ground(g, now, s.blaze, true)


# --- Saving -------------------------------------------------------------------

## What the world save keeps (world.json "fire"): the burnt and knocked-down
## plants and the charred ground, with their game times. Burning fires are
## not kept (a save in the middle of a fire comes back put out).
func to_save() -> Dictionary:
	var plants := []
	for key: String in burnt:
		var b: Array = burnt[key]
		var foot: Vector3 = b[0]
		plants.append([key, foot.x, foot.y, foot.z, float(b[1]), String(b[2]), float(b[3]), bool(b[4]) if b.size() > 4 else false])
	var marks := []
	for sc: Array in scars.values():
		marks.append([float(sc[0]), float(sc[1]), float(sc[2]), float(sc[3])])
	return {"burnt": plants, "scars": marks}


## Puts back what to_save kept (the burnt dictionary stays the same object:
## the plant finders hold it as their hidden set).
func from_save(d: Dictionary) -> void:
	burnt.clear()
	_next_regrow = INF
	for r: Variant in d.get("burnt", []):
		if not r is Array or (r as Array).size() < 8:
			continue
		var at := float(r[6])
		burnt[str(r[0])] = [Vector3(float(r[1]), float(r[2]), float(r[3])), float(r[4]), StringName(str(r[5])), at, bool(r[7])]
		_next_regrow = minf(_next_regrow, at)
	scars.clear()
	_scar_cells.clear()
	_next_fade = INF
	var keep_now := game_now
	for r: Variant in d.get("scars", []):
		if not r is Array or (r as Array).size() < 4:
			continue
		game_now = float(r[3])
		add_scar(Vector3(float(r[0]), 0.0, float(r[1])), float(r[2]))
	game_now = keep_now
	scar_version += 1
	version += 1


# --- Scars --------------------------------------------------------------------

## Game seconds a scar lasts (SCAR_DAYS in-game days).
func scar_life() -> float:
	return FireRules.SCAR_DAYS * day_length


## Chars the ground within `radius` of `at` now (a scar a little closer than
## SCAR_MERGE to a bigger one only makes it fresh again).
func add_scar(at: Vector3, radius: float) -> void:
	var c := _scar_cell(at.x, at.z)
	for id: int in _scar_cells.get(c, []):
		var sc: Array = scars[id]
		if float(sc[2]) >= radius and Vector2(float(sc[0]) - at.x, float(sc[1]) - at.z).length() <= FireRules.SCAR_MERGE:
			sc[3] = game_now
			scar_version += 1
			return
	var id := _next_scar
	_next_scar += 1
	scars[id] = [at.x, at.z, radius, game_now]
	var lo := _scar_cell(at.x - radius, at.z - radius)
	var hi := _scar_cell(at.x + radius, at.z + radius)
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var k := Vector2i(x, z)
			if not _scar_cells.has(k):
				_scar_cells[k] = []
			(_scar_cells[k] as Array).append(id)
	_next_fade = minf(_next_fade, game_now + scar_life())
	scar_version += 1
	if scars.size() > max_scars:
		_drop_scar(scars.keys()[0])  # ids grow, so the first is about the oldest


## True where the grass has burnt and not grown back enough to burn again.
func is_scorched(at: Vector3) -> bool:
	for id: int in _scar_cells.get(_scar_cell(at.x, at.z), []):
		var sc: Array = scars[id]
		var r := float(sc[2]) - 0.3
		if Vector2(float(sc[0]) - at.x, float(sc[1]) - at.z).length_squared() <= r * r \
				and FireRules.scar_bare(game_now - float(sc[3]), scar_life()) >= FireRules.SCAR_BURNT_OUT:
			return true
	return false


## Scars within `range_m` of `near` (INF: all) for a client: x, z, radius,
## game seconds it burnt, four floats each.
func scar_records(near: Vector3 = Vector3.INF, range_m: float = INF) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for sc: Array in scars.values():
		if near != Vector3.INF and Vector2(float(sc[0]) - near.x, float(sc[1]) - near.z).length_squared() > range_m * range_m:
			continue
		out.append_array([float(sc[0]), float(sc[1]), float(sc[2]), float(sc[3])])
	return out


func _fade_scars() -> void:
	_next_fade = INF
	var life := scar_life()
	for id: int in scars.keys():
		var t := float(scars[id][3]) + life
		if t <= game_now:
			_drop_scar(id)
		else:
			_next_fade = minf(_next_fade, t)


func _drop_scar(id: int) -> void:
	var sc: Array = scars.get(id, [])
	if sc.is_empty():
		return
	scars.erase(id)
	var r := float(sc[2])
	var lo := _scar_cell(float(sc[0]) - r, float(sc[1]) - r)
	var hi := _scar_cell(float(sc[0]) + r, float(sc[1]) + r)
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var k := Vector2i(x, z)
			var ids: Array = _scar_cells.get(k, [])
			ids.erase(id)
			if ids.is_empty():
				_scar_cells.erase(k)
	scar_version += 1


static func _scar_cell(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / FireRules.SCAR_CELL), floori(z / FireRules.SCAR_CELL))


func _ids_near(at: Vector3) -> Array:
	return _hash.get(FireRules.cell_of(at), [])


## Plants nearest `at` first (the nearest catch first in a spread pass).
static func _sorted(plants: Array, at: Vector3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Dictionary in plants:
		if (p["def"] as FloraDef).flammability > 0.0:
			out.append(p)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a["position"] as Vector3).distance_squared_to(at) < (b["position"] as Vector3).distance_squared_to(at))
	return out


func _blocked(at: Vector3) -> bool:
	return blocked.is_valid() and bool(blocked.call(at))


func _count(what: String) -> void:
	stats[what] = int(stats.get(what, 0)) + 1

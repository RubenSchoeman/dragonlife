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
## server seconds it grows back, knocked down (a rock spit; else burnt)].
## Also the "hidden" set of the server's plant finders.
var burnt := {}
## Blaze id -> {"starter": net id of the dragon that lit it (0: none),
## "lit": plants it has lit, "live": fires of it still burning}.
var blazes := {}
## Limits and ratios (the `fire` console command sets them).
var max_blaze := FireRules.MAX_BLAZE
var max_fires := FireRules.MAX_FIRES
var max_burnt := FireRules.MAX_BURNT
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
var rng := RandomNumberGenerator.new()
## Counts for tests and the `fire` command: "ground", "plants" (lit by a
## breath or the console), "spread", "burnt", "doused", "refused" (a blaze
## or the whole field at its limit).
var stats := {}

var _hash := {}  # Vector2i -> Array[int] of fire ids
var _plant_fire := {}  # plant key -> fire id
var _starter_blaze := {}  # starter net id -> its live blaze
var _next_id := 1
var _next_blaze := 1
var _spread_wait := 0.0
var _next_regrow := INF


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
	blazes[b] = {"starter": starter, "lit": 0, "live": 0}
	return b


## Sets the ground at `at` alight for blaze `blaze`, or feeds burning ground
## already within MERGE_DISTANCE (it burns longer). Returns the fire, or null
## at the limit.
func light_ground(at: Vector3, now: float, blaze: int) -> FireSpot:
	for id: int in _ids_near(at):
		var s: FireSpot = fires[id]
		if not s.is_plant() and s.position.distance_to(at) <= FireRules.MERGE_DISTANCE:
			s.ends = maxf(s.ends, now + FireRules.GROUND_SECONDS * burn_ratio)
			return s
	if fires.size() >= max_fires or not blazes.has(blaze):
		_count("refused")
		return null
	if _blocked(at):
		_count("blocked")
		return null
	var s := FireSpot.new()
	s.kind = FireSpot.GROUND
	s.position = at
	s.ends = now + FireRules.GROUND_SECONDS * burn_ratio
	if find_plants.is_valid():
		s.neighbours = _sorted(find_plants.call(at, s.radius + 2.5), at)
	_add(s, now, blaze)
	_count("ground")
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
## rock spit, Phase 31): gone like a burnt one for BURNT_REGROW s, drawn
## lying; a fire on it goes out. False when it is gone already.
func knock(plant: Dictionary, now: float) -> bool:
	var key: String = plant["key"]
	var def: FloraDef = plant["def"]
	if def == null or burnt.has(key):
		return false
	if _plant_fire.has(key):
		var s: FireSpot = fires.get(_plant_fire[key])
		if s != null:
			_remove(s, false, now)
	var at := now + FireRules.BURNT_REGROW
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
	version += 1


## Advances `dt` seconds to server time `now`: fires go out (plants become
## burnt), burning plants and ground light their neighbours, burnt plants
## grow back.
func step(now: float, dt: float) -> void:
	for s: FireSpot in fires.values():
		if now >= s.ends:
			_remove(s, s.is_plant(), now)
	_spread_wait -= dt
	if _spread_wait <= 0.0 and spread_ratio > 0.0:
		_spread_wait += FireRules.SPREAD_EVERY
		for s: FireSpot in fires.values():
			_spread(s, now, FireRules.SPREAD_EVERY)
	if now >= _next_regrow:
		_regrow(now)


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
	return "%d fires (%d plants, %d ground), %d burnt plants, %d blazes; limits: %d plants a blaze, %d fires; spread x%.2f, burn x%.2f; %s" % [
			fires.size(), _plant_fire.size(), fires.size() - _plant_fire.size(), burnt.size(), blazes.size(),
			max_blaze, max_fires, spread_ratio, burn_ratio, str(stats)]


# --- Inside -------------------------------------------------------------------

func _spread(s: FireSpot, now: float, dt: float) -> void:
	if s.neighbours.is_empty():
		return
	var per_second := FireRules.SPREAD_PER_SECOND
	var reach := FireRules.spread_reach(s.scale)
	if s.is_plant():
		if now - s.started < FireRules.SPREAD_DELAY:
			return
	else:
		per_second = FireRules.GROUND_LIGHT_PER_SECOND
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
		if rng.randf() < FireRules.light_chance(per_second, def.flammability, dist, reach, dt, spread_ratio):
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
			var at := now + FireRules.BURNT_REGROW
			burnt[s.plant_key] = [s.position, s.scale, s.flora_id, at, false]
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

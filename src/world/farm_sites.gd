class_name FarmSites
extends RefCounted
## Where the farms stand: each castle (CastleSites) has a few, NEAR..FAR m
## from its middle, worked out from the seed and the castle alone, the same on
## every machine (rule 2: never sent or saved). Spots on rings round the
## castle are checked once (dry, a biome humans build in, flat enough for the
## yard, clear of caves, nests and lairs, with no deep water on the way to the
## castle, nearer this castle than any other by MARGIN); the flattest are
## taken one by one, each at least APART from the ones before. How many a
## castle wants comes from its style (CastleDef.farms_min..farms_max).
## Cached per castle. Plain class. See docs/design/farms.md.

## A farm's yard middle lies this far from its castle's middle (m).
const NEAR := 150.0
const FAR := 350.0
## Rings and spots on each ring tried.
const RINGS := 7
const SPOKES := 28
## Side of the yard checked (m): no farm style's yard may be bigger.
const YARD := 32.0
## Ground samples along each side of the yard (GRID x GRID).
const GRID := 5
## All of the yard this high over the sea (m)...
const MIN_HEIGHT := 4.0
## ...and its ground rising at most this (m): the terrace's height on its
## low side (an earth yard behind a dry-stone wall; the hills are steep).
const MAX_BUMP := 6.0
## The terrace's top stands this far over the highest ground (m).
const PLINTH_LIFT := 0.2
## Two farms' middles at least this far apart (m): their fields need room.
const APART := 120.0
## A farm is at least this much nearer its own castle than any other (m), so
## farms of two castles never crowd each other.
const MARGIN := 120.0
## No farm within this distance of a species nest or a lair (m), as castles.
const CLEARANCE := 400.0
## The way to the castle is sampled this often (m); water deeper than
## WADE (m) on it fails the spot.
const WAY_STEP := 16.0
const WADE := 0.5
## Most farms a castle style may ask for.
const MAX_FARMS := 3

var castles: CastleSites
var shape: TerrainShape
var biomes: BiomeSet
## Biome ids farms are built in (the castles' by default).
var build_biomes := {}
## Why spots failed: reason -> count (for tuning and the console).
var rejected := {}
## castle id -> Array[FarmSite].
var _cache := {}


func _init(p_castles: CastleSites, p_build_biomes: Dictionary = {}) -> void:
	castles = p_castles
	shape = castles.shape
	biomes = castles.biomes
	build_biomes = p_build_biomes if not p_build_biomes.is_empty() else castles.build_biomes


## The farms of `castle` (worked out on first ask), by index.
func farms_of(castle: CastleSite) -> Array[FarmSite]:
	if castle == null:
		return []
	if not _cache.has(castle.id):
		_cache[castle.id] = _work_out(castle)
	return _cache[castle.id]


## Whether a castle's farms have been worked out already.
func is_known(castle_id: StringName) -> bool:
	return _cache.has(castle_id)


## The farm with this id ("<castle id>/<index>"), or null.
func by_id(id: StringName) -> FarmSite:
	var parts := String(id).split("/")
	if parts.size() != 2 or not parts[1].is_valid_int():
		return null
	var castle := castles.by_id(StringName(parts[0]))
	if castle == null:
		return null
	for f in farms_of(castle):
		if f.index == int(parts[1]):
			return f
	return null


## Every farm whose middle is within `radius` of `from` (x, z), nearest first.
func near(from: Vector3, radius: float) -> Array[FarmSite]:
	var out: Array[FarmSite] = []
	for c in castles.near(from, radius + FAR):
		for f in farms_of(c):
			if CastleSites.flat(f.centre, from) <= radius:
				out.append(f)
	out.sort_custom(func(a: FarmSite, b: FarmSite) -> bool: return CastleSites.flat(a.centre, from) < CastleSites.flat(b.centre, from))
	return out


## The farm nearest `from` within `max_distance`, or null.
func nearest(from: Vector3, max_distance: float = 10000.0) -> FarmSite:
	var all := near(from, max_distance)
	return all[0] if not all.is_empty() else null


## The farms whose yard (widened by `margin`) may reach into `rect` (x, z),
## working out what it needs. For FloraScatter: ask on the main thread.
func touching(rect: Rect2, margin: float = 0.0) -> Array[FarmSite]:
	var out: Array[FarmSite] = []
	var reach := YARD * 0.5 * sqrt(2.0) + margin
	var grown := rect.grow(reach)
	for c in castles.touching(grown, FAR):
		for f in farms_of(c):
			if grown.has_point(Vector2(f.centre.x, f.centre.z)):
				out.append(f)
	return out


## The farm whose yard (widened by `margin`) covers (x, z), or null. Only
## farms already worked out are looked at (cheap enough for every plant).
func covering(x: float, z: float, margin: float = 0.0) -> FarmSite:
	for farms: Array in _cache.values():
		for f: FarmSite in farms:
			if f.covers(x, z, margin):
				return f
	return null


func _work_out(castle: CastleSite) -> Array[FarmSite]:
	var out: Array[FarmSite] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([shape.world_seed, castle.cell.x, castle.cell.y, 0xfa53])
	var lo := castle.def.farms_min if castle.def != null else 0
	var hi := castle.def.farms_max if castle.def != null else 0
	var wanted := rng.randi_range(mini(lo, hi), hi)
	var start := rng.randf() * TAU
	var seeds: Array[int] = []
	for i in MAX_FARMS:
		seeds.append(rng.randi())
	if wanted <= 0:
		return out
	var middle := Vector2(castle.centre.x, castle.centre.z)
	var others: Array[CastleSite] = castles.near(castle.centre, FAR * 2.0 + MARGIN)
	others.erase(castle)
	var spots: Array[FarmSite] = []
	for ring in RINGS:
		var radius := lerpf(NEAR, FAR, ring / float(RINGS - 1))
		for spoke in SPOKES:
			# Each ring is turned half a spoke from the last.
			var angle := start + (spoke + 0.5 * (ring % 2)) * TAU / SPOKES
			var pos := middle + Vector2(cos(angle), sin(angle)) * radius
			var site := try_spot(pos, middle, others)
			if site != null:
				site.distance = radius
				spots.append(site)
	# Flattest first; ties go to the nearer.
	spots.sort_custom(func(a: FarmSite, b: FarmSite) -> bool:
		var ba := a.ground_high - a.ground_low
		var bb := b.ground_high - b.ground_low
		return ba < bb if not is_equal_approx(ba, bb) else a.distance < b.distance)
	for s in spots:
		if out.size() >= wanted:
			break
		var crowded := false
		for f in out:
			if CastleSites.flat(f.centre, s.centre) < APART:
				crowded = true
				break
		if crowded:
			continue
		s.castle_id = castle.id
		s.index = out.size()
		s.id = StringName("%s/%d" % [castle.id, s.index])
		s.layout_seed = seeds[s.index]
		out.append(s)
	return out


## A farm yard at `pos` (x, z) facing the castle at `castle_at`, or null
## when the spot fails a check. `others`: the other castles near.
func try_spot(pos: Vector2, castle_at: Vector2, others: Array[CastleSite] = []) -> FarmSite:
	var own := pos.distance_to(castle_at)
	for c in others:
		if Vector2(c.centre.x, c.centre.z).distance_to(pos) < own + MARGIN:
			return _reject(&"margin")  # nearer another castle
	var s := shape.sample(pos.x, pos.y)
	if s[4] > 0.05:
		return _reject(&"cave")  # a cave opens here
	var biome := biomes.classify(s[0], s[1], s[2], s[3])
	if biome == null or not build_biomes.has(biome.id):
		return _reject(&"biome")
	for nest in castles.nests:
		if nest.distance_to(pos) < CLEARANCE:
			return _reject(&"nest")
	var yaw := FarmSite.yaw_facing(castle_at - pos)
	var lo := INF
	var hi := -INF
	var half := YARD * 0.5
	for gx in GRID:
		for gz in GRID:
			var local := Vector2(lerpf(-half, half, gx / float(GRID - 1)), lerpf(-half, half, gz / float(GRID - 1)))
			var p := pos + local.rotated(yaw)
			var h := shape.height_at(p.x, p.y)
			if h < TerrainShape.SEA_LEVEL + MIN_HEIGHT:
				return _reject(&"wet")
			lo = minf(lo, h)
			hi = maxf(hi, h)
			if hi - lo > MAX_BUMP:
				return _reject(&"bump")
	if not dry_way(pos, castle_at):
		return _reject(&"way")
	if castles.lair_near(pos, CLEARANCE):
		return _reject(&"lair")  # last: the first look at a territory cell is dear
	var site := FarmSite.new()
	site.yaw = yaw
	site.footprint = YARD
	site.ground_low = lo
	site.ground_high = hi
	site.base = hi + PLINTH_LIFT
	site.centre = Vector3(pos.x, site.base, pos.y)
	site.biome = biome.id
	return site


## Whether the straight way from `a` to `b` (x, z) crosses no water deeper
## than WADE.
func dry_way(a: Vector2, b: Vector2) -> bool:
	var steps := maxi(1, ceili(a.distance_to(b) / WAY_STEP))
	for i in steps + 1:
		var p := a.lerp(b, i / float(steps))
		if shape.water_depth_at(p.x, p.y) > WADE:
			return false
	return true


func _reject(reason: StringName) -> FarmSite:
	rejected[reason] = int(rejected.get(reason, 0)) + 1
	return null

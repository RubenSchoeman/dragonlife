class_name NestSites
extends RefCounted
## Where each species' nest is: worked out from the seed alone, the same on
## every machine (rule 2: nothing is sent or saved). The nest is the good spot
## nearest the world centre: in one of the species' home biomes, on land,
## fairly flat and near drinkable water (a hatchling cannot fly to water).
## See docs/design/life_cycle.md, "Nests and the new-game flow".

## Candidate spots lie on a square spiral this far apart (m)...
const STEP := 48.0
## ...out to this far from the centre (m).
const MAX_RADIUS := 3000.0
## The ground must be at least this high above sea level (m).
const MIN_HEIGHT := 2.0
## Highest minus lowest ground across the nest's FLAT_SPAN may be at most this (m).
const MAX_BUMP := 2.5
const FLAT_SPAN := 8.0
## Water at least WATER_DEPTH deep must be within this distance (m).
const WATER_RANGE := 120.0
const WATER_DEPTH := 0.5
## Rings of the water search (m) and points per ring.
const WATER_RINGS: Array[float] = [20.0, 40.0, 60.0, 80.0, 100.0, 120.0]
const WATER_POINTS := 16
## Siblings' eggs lie round the nest centre this far out (m); the first in the middle.
const EGG_RING := 1.8

var shape: TerrainShape
var biomes: BiomeSet
## Species id -> Vector2 (x, z) or Vector2.INF (no home biome in range).
var _cache := {}


func _init(p_shape: TerrainShape, p_biomes: BiomeSet) -> void:
	shape = p_shape
	biomes = p_biomes


## The nest of a species (x, z), or Vector2.INF when no spot of its home
## biomes is within MAX_RADIUS. Searched once per species (a few ms; ~40 ms
## when nothing is found), then cached.
func site_of(def: DragonDef) -> Vector2:
	if not _cache.has(def.id):
		_cache[def.id] = search(shape, biomes, def.home_biomes)
	return _cache[def.id]


## The nest of a species as a point on the ground, or Vector3.INF.
func ground_of(def: DragonDef) -> Vector3:
	var p := site_of(def)
	if p == Vector2.INF:
		return Vector3.INF
	return Vector3(p.x, shape.height_at(p.x, p.y), p.y)


## Where the n-th egg in a nest lies, relative to the nest centre (x, z):
## the first in the middle, the others round a small ring.
static func egg_offset(n: int) -> Vector2:
	if n <= 0:
		return Vector2.ZERO
	var angle := float(n - 1) * TAU / 6.0
	return Vector2(cos(angle), sin(angle)) * EGG_RING


## The first spot (spiral order from the centre) that `qualifies`; if none
## has water near, the first that is good but for the water.
static func search(p_shape: TerrainShape, p_biomes: BiomeSet, home: Array[StringName]) -> Vector2:
	if home.is_empty():
		return Vector2.INF
	var dry := Vector2.INF
	for ring in int(MAX_RADIUS / STEP) + 1:
		for p in TerrainShape._ring_points(ring):
			var pos := Vector2(p) * STEP
			if not _is_good_ground(p_shape, p_biomes, home, pos):
				continue
			if has_water_near(p_shape, pos):
				return pos
			if dry == Vector2.INF:
				dry = pos
	return dry


## Whether a spot is a good nest: home biome, land, flat, water near.
static func qualifies(p_shape: TerrainShape, p_biomes: BiomeSet, home: Array[StringName], pos: Vector2) -> bool:
	return _is_good_ground(p_shape, p_biomes, home, pos) and has_water_near(p_shape, pos)


static func _is_good_ground(p_shape: TerrainShape, p_biomes: BiomeSet, home: Array[StringName], pos: Vector2) -> bool:
	var s := p_shape.sample(pos.x, pos.y)
	var h := s[0]
	if h < TerrainShape.SEA_LEVEL + MIN_HEIGHT or s[4] > 0.05:
		# In the sea, on a beach, or where caves open to the sky.
		return false
	var biome := p_biomes.classify(s[0], s[1], s[2], s[3])
	if biome == null or not home.has(biome.id):
		return false
	return bump(p_shape, pos, h) <= MAX_BUMP


## Highest minus lowest ground over a FLAT_SPAN square round `pos` (centre,
## corners and edge middles).
static func bump(p_shape: TerrainShape, pos: Vector2, h_center: float = NAN) -> float:
	var half := FLAT_SPAN * 0.5
	var lo := h_center if not is_nan(h_center) else p_shape.height_at(pos.x, pos.y)
	var hi := lo
	for dx: float in [-half, 0.0, half]:
		for dz: float in [-half, 0.0, half]:
			if dx == 0.0 and dz == 0.0:
				continue
			var h := p_shape.height_at(pos.x + dx, pos.y + dz)
			lo = minf(lo, h)
			hi = maxf(hi, h)
	return hi - lo


## Whether water WATER_DEPTH deep (sea or lake) is within WATER_RANGE.
static func has_water_near(p_shape: TerrainShape, pos: Vector2) -> bool:
	return water_near(p_shape, pos) != Vector2.INF


## The nearest water point found round `pos` (rings out to WATER_RANGE), or Vector2.INF.
static func water_near(p_shape: TerrainShape, pos: Vector2) -> Vector2:
	for r in WATER_RINGS:
		for i in WATER_POINTS:
			var angle := TAU * i / WATER_POINTS
			var p := pos + Vector2(cos(angle), sin(angle)) * r
			if p_shape.water_depth_at(p.x, p.y) >= WATER_DEPTH:
				return p
	return Vector2.INF

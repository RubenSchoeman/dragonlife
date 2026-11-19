class_name FloraFinder
extends RefCounted
## Finds plants of some kinds (edible ones, climbable trees) near a point,
## from the same deterministic scatter the client draws. Cells are cached.
## See docs/design/fauna.md.

## Cached cells before the cache is emptied.
const CACHE_CELLS := 256

var shape: TerrainShape
var biomes: BiomeSet
var flora: FloraSet
## Plants standing in dug holes are gone (null = no digging).
var edit_log: EditLog
## No plants stand on castles, farm yards and fields (null = none; the server
## sets the world's).
var castles: CastleSites
var farms: FarmSites
var _defs: Array[FloraDef] = []
## cell -> scatter result (flora id -> PackedFloat32Array)
var _cache := {}


## `wanted`: FloraDef -> bool, which kinds to find.
func _init(p_shape: TerrainShape, p_biomes: BiomeSet, p_flora: FloraSet, wanted: Callable, p_edit_log: EditLog = null) -> void:
	shape = p_shape
	biomes = p_biomes
	flora = p_flora
	edit_log = p_edit_log
	for def in flora.all():
		if wanted.call(def):
			_defs.append(def)


static func edible(p_shape: TerrainShape, p_biomes: BiomeSet, p_flora: FloraSet, p_edit_log: EditLog = null) -> FloraFinder:
	return FloraFinder.new(p_shape, p_biomes, p_flora, func(d: FloraDef) -> bool: return d.food != &"", p_edit_log)


static func climbable(p_shape: TerrainShape, p_biomes: BiomeSet, p_flora: FloraSet, p_edit_log: EditLog = null) -> FloraFinder:
	return FloraFinder.new(p_shape, p_biomes, p_flora, func(d: FloraDef) -> bool: return d.climbable, p_edit_log)


func is_empty() -> bool:
	return _defs.is_empty()


## The nearest plant whose base is within `reach` + half its size of
## `point` (horizontally, and within 3 m up or down): {"key", "def",
## "position", "scale"}, or {} if none.
func nearest(point: Vector3, reach: float) -> Dictionary:
	return _nearest(point, reach, false)


## The nearest tree whose trunk (base to `trunk_height` × scale) passes
## within `reach` of `point`; same result as `nearest`.
func nearest_trunk(point: Vector3, reach: float) -> Dictionary:
	return _nearest(point, reach, true)


## Every plant whose base is within `radius` of `point` (3D, radius up to
## a cell): [{"key", "def", "position", "scale"}].
func within(point: Vector3, radius: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _defs.is_empty():
		return out
	var c := FloraScatter.cell_of(point.x, point.z)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var cell := c + Vector2i(dx, dz)
			var plants := _cell(cell)
			for id: StringName in plants:
				var arr: PackedFloat32Array = plants[id]
				for i in range(0, arr.size(), FloraScatter.STRIDE):
					var base := Vector3(arr[i], arr[i + 1], arr[i + 2])
					if base.distance_squared_to(point) > radius * radius:
						continue
					if edit_log != null and edit_log.is_dug(base, -FloraLayer.DUG_MARGIN):
						continue
					out.append({"key": PlantHarvest.key(cell, id, i / FloraScatter.STRIDE), "def": flora.get_by_id(id),
							"position": base, "scale": arr[i + 4]})
	return out


func _nearest(point: Vector3, reach: float, trunk: bool) -> Dictionary:
	if _defs.is_empty():
		return {}
	var best := {}
	var best_d := INF
	var c := FloraScatter.cell_of(point.x, point.z)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var cell := c + Vector2i(dx, dz)
			var plants := _cell(cell)
			for id: StringName in plants:
				var arr: PackedFloat32Array = plants[id]
				for i in range(0, arr.size(), FloraScatter.STRIDE):
					var base := Vector3(arr[i], arr[i + 1], arr[i + 2])
					var d := 0.0
					if trunk:
						var def: FloraDef = flora.get_by_id(id)
						if point.y < base.y - 1.0 or point.y > base.y + def.trunk_height * arr[i + 4] + 1.0:
							continue
						d = Vector2(base.x - point.x, base.z - point.z).length() - 0.4 * arr[i + 4]
					else:
						if absf(base.y - point.y) > 3.0:
							continue
						d = Vector2(base.x - point.x, base.z - point.z).length() - 0.5 * arr[i + 4]
					if d > reach or d >= best_d:
						continue
					if edit_log != null and edit_log.is_dug(base, -FloraLayer.DUG_MARGIN):
						continue
					best_d = d
					best = {"key": PlantHarvest.key(cell, id, i / FloraScatter.STRIDE), "def": flora.get_by_id(id),
							"position": base, "scale": arr[i + 4]}
	return best


func _cell(cell: Vector2i) -> Dictionary:
	if not _cache.has(cell):
		if _cache.size() >= CACHE_CELLS:
			_cache.clear()
		_cache[cell] = FloraScatter.scatter(shape, biomes, flora, _defs, cell, FloraScatter.castles_for(castles, cell),
				FloraScatter.farms_for(farms, cell))
	return _cache[cell]

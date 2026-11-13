class_name EdiblePlants
extends RefCounted
## Finds the edible plants (flora with a `food`) near a point, from the same
## deterministic scatter the client draws. Server side; cells are cached.
## See docs/design/fauna.md.

## Cached cells before the cache is emptied.
const CACHE_CELLS := 256

var shape: TerrainShape
var biomes: BiomeSet
var flora: FloraSet
## Plants standing in dug holes are gone (null = no digging).
var edit_log: EditLog
var _defs: Array[FloraDef] = []
## cell -> scatter result (flora id -> PackedFloat32Array)
var _cache := {}


func _init(p_shape: TerrainShape, p_biomes: BiomeSet, p_flora: FloraSet, p_edit_log: EditLog = null) -> void:
	shape = p_shape
	biomes = p_biomes
	flora = p_flora
	edit_log = p_edit_log
	for def in flora.all():
		if def.food != &"":
			_defs.append(def)


func is_empty() -> bool:
	return _defs.is_empty()


## The nearest edible plant whose base is within `reach` + half its size of
## `point` (horizontally, and within 3 m up or down): {"key", "def",
## "position", "scale"}, or {} if none.
func nearest(point: Vector3, reach: float) -> Dictionary:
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
					if absf(base.y - point.y) > 3.0:
						continue
					var d := Vector2(base.x - point.x, base.z - point.z).length() - 0.5 * arr[i + 4]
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
		_cache[cell] = FloraScatter.scatter(shape, biomes, flora, _defs, cell)
	return _cache[cell]

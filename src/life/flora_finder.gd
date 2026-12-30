class_name FloraFinder
extends RefCounted
## Finds plants of some kinds (edible ones, climbable trees) near a point,
## from the same deterministic scatter the client draws. Cells are cached.
## See docs/design/fauna.md.

## Cached cells before the cache is emptied.
const CACHE_CELLS := 256
## A trunk's radius per unit of the tree's scale (m), for climbing reach and
## for the crosshair and shots meeting it.
const TRUNK_RADIUS := 0.4
## The biggest tree scale in the game (redwoods): how far over a cell's edge a
## trunk can reach.
const MAX_TREE_SCALE := 8.0

var shape: TerrainShape
var biomes: BiomeSet
var flora: FloraSet
## Plants standing in dug holes are gone (null = no digging).
var edit_log: EditLog
## No plants stand on castles, farm yards and fields (null = none; the server
## sets the world's).
var castles: CastleSites
## No plants round the ancient trees' feet (null = none).
var trees: AncientTreeSites
var farms: FarmSites
## Nor on roads (null = none). A cell is not cached until the roads that
## may cross it are routed (workers are asked; FloraScatter.routes_ready).
var roads: RoadNet
## Plants that are gone for now: plant key -> anything (burnt ones,
## FireField.burnt, shared; empty = none).
var hidden := {}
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


## Every plant whose base is within `radius` of `point` (3D): [{"key", "def", "position", "scale"}].
## `trunks`: a tree counts from the nearest point of its trunk, not its foot
## (a dragon at a redwood's crown is 40 m over its foot).
func within(point: Vector3, radius: float, trunks := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _defs.is_empty():
		return out
	# Only the cells the circle reaches (a plant's base is in its own cell).
	var lo := FloraScatter.cell_of(point.x - radius, point.z - radius)
	var hi := FloraScatter.cell_of(point.x + radius, point.z + radius)
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			var cell := Vector2i(cx, cz)
			var plants := _cell(cell)
			for id: StringName in plants:
				var arr: PackedFloat32Array = plants[id]
				var tall: float = flora.get_by_id(id).trunk_height if trunks and flora.get_by_id(id).climbable else 0.0
				for i in range(0, arr.size(), FloraScatter.STRIDE):
					var base := Vector3(arr[i], arr[i + 1], arr[i + 2])
					var near := base + Vector3.UP * clampf(point.y - base.y, 0.0, tall * arr[i + 4])
					if arr[i + 4] <= 0.0 or near.distance_squared_to(point) > radius * radius:
						continue
					if edit_log != null and edit_log.is_dug(base, -FloraLayer.DUG_MARGIN):
						continue
					var key := PlantHarvest.key(cell, id, i / FloraScatter.STRIDE)
					if hidden.has(key):
						continue
					out.append({"key": key, "def": flora.get_by_id(id), "position": base, "scale": arr[i + 4]})
	return out


## How far along `ray` ([origin, unit dir]) it first meets a tree's trunk
## (base to `trunk_height` × scale, radius TRUNK_RADIUS × scale, as
## `nearest_trunk`), looking at most `reach` m; INF when none.
func trunk_hit(ray: Array[Vector3], reach: float) -> float:
	if _defs.is_empty() or reach <= 0.0 or reach == INF:
		return INF
	var end := ray[0] + ray[1] * reach
	var lo := FloraScatter.cell_of(minf(ray[0].x, end.x) - TRUNK_RADIUS * MAX_TREE_SCALE, minf(ray[0].z, end.z) - TRUNK_RADIUS * MAX_TREE_SCALE)
	var hi := FloraScatter.cell_of(maxf(ray[0].x, end.x) + TRUNK_RADIUS * MAX_TREE_SCALE, maxf(ray[0].z, end.z) + TRUNK_RADIUS * MAX_TREE_SCALE)
	var best := INF
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			var cell := Vector2i(cx, cz)
			var plants := _cell(cell)
			for id: StringName in plants:
				var def: FloraDef = flora.get_by_id(id)
				var arr: PackedFloat32Array = plants[id]
				for i in range(0, arr.size(), FloraScatter.STRIDE):
					var scale := arr[i + 4]
					if scale <= 0.0:
						continue  # on a road
					var base := Vector3(arr[i], arr[i + 1], arr[i + 2])
					var t := AimRules.trunk_hit(ray, base, TRUNK_RADIUS * scale, def.trunk_height * scale)
					if t > reach or t >= best:
						continue
					if edit_log != null and edit_log.is_dug(base, -FloraLayer.DUG_MARGIN):
						continue
					if hidden.has(PlantHarvest.key(cell, id, i / FloraScatter.STRIDE)):
						continue
					best = t
	return best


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
					if arr[i + 4] <= 0.0:
						continue  # on a road
					var base := Vector3(arr[i], arr[i + 1], arr[i + 2])
					var d := 0.0
					if trunk:
						var def: FloraDef = flora.get_by_id(id)
						if point.y < base.y - 1.0 or point.y > base.y + def.trunk_height * arr[i + 4] + 1.0:
							continue
						d = Vector2(base.x - point.x, base.z - point.z).length() - TRUNK_RADIUS * arr[i + 4]
					else:
						if absf(base.y - point.y) > 3.0:
							continue
						d = Vector2(base.x - point.x, base.z - point.z).length() - 0.5 * arr[i + 4]
					if d > reach or d >= best_d:
						continue
					if edit_log != null and edit_log.is_dug(base, -FloraLayer.DUG_MARGIN):
						continue
					var key := PlantHarvest.key(cell, id, i / FloraScatter.STRIDE)
					if hidden.has(key):
						continue
					best_d = d
					best = {"key": key, "def": flora.get_by_id(id), "position": base, "scale": arr[i + 4]}
	return best


func _cell(cell: Vector2i) -> Dictionary:
	if _cache.has(cell):
		return _cache[cell]
	var routed := FloraScatter.routes_ready(roads, cell)
	var plants := FloraScatter.scatter(shape, biomes, flora, _defs, cell, FloraScatter.castles_for(castles, cell),
			FloraScatter.farms_for(farms, cell), FloraScatter.roads_for(roads, cell), FloraScatter.trees_for(trees, cell))
	if routed:
		if _cache.size() >= CACHE_CELLS:
			_cache.clear()
		_cache[cell] = plants
	return plants

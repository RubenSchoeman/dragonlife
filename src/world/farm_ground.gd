class_name FarmGround
extends RefCounted
## Where creatures stand on a farm (as CastleGround for castles): the
## terrace top in the yard, the top of a fence, building or well where one
## stands (a fence is a step an animal cannot climb), and the gate ramp down
## the front. Elsewhere the terrain. Broken segments (FarmSite.broken) are
## left out. Each farm's yard is rasterised once into a height grid
## (rebuilt when its `broken_version` changes) so a sample costs a lookup.
## Plain class, used by WorldCreatureTerrain. See docs/design/farms.md,
## "Phase 25".

## Grid cell (m) of a yard's height grid.
const CELL := 0.25
## Fences are drawn this much (m) thicker each side in the grid, so an
## animal's step (up to ~0.6 m running) cannot pass over one.
const FENCE_GROW := 0.2
## Boxes starting this high or more over the terrace are walked under.
const OVERHEAD := 1.0
## Spatial index cell (m) for finding the farm under a point.
const INDEX_CELL := 64.0

## Where the farms stand (null: only `extra`).
var sites: FarmSites
## Farms checked as well (tests).
var extra: Array[FarmSite] = []
var _index := {}  # Vector2i -> Array[FarmSite]
var _version := -1
var _grids := {}  # farm id -> [broken_version, PackedFloat32Array]


func _init(p_sites: FarmSites = null) -> void:
	sites = p_sites


## The farm whose yard or gate ramp covers (x, z), or null (only farms
## worked out already).
func site_at(x: float, z: float) -> FarmSite:
	for f in extra:
		if _touches(f, x, z):
			return f
	if sites == null:
		return null
	if _version != sites.version:
		_reindex()
	var list: Variant = _index.get(Vector2i(floori(x / INDEX_CELL), floori(z / INDEX_CELL)))
	if list == null:
		return null
	for f: FarmSite in list:
		if _touches(f, x, z):
			return f
	return null


## Standing height at (x, z) where the terrain is at `ground`.
func height_at(x: float, z: float, ground: float) -> float:
	var f := site_at(x, z)
	return ground if f == null else stand(f, x, z, ground)


## Standing height on farm `f` at (x, z), the terrain being at `ground`.
func stand(f: FarmSite, x: float, z: float, ground: float) -> float:
	var local := Vector2(x - f.centre.x, z - f.centre.z).rotated(-f.yaw)
	var half := f.footprint * 0.5
	if absf(local.x) > half or absf(local.y) > half:
		if f.on_ramp(local):
			var size := f.ramp_size()
			var d := -half - local.y
			return maxf(ground, f.base - size.y * d / maxf(size.x, 0.001))
		return ground
	var grid := _grid(f)
	var n := _side(f)
	var i := clampi(floori((local.x + half) / CELL), 0, n - 1)
	var j := clampi(floori((local.y + half) / CELL), 0, n - 1)
	return f.base + grid[j * n + i]


## Forgets a farm's grid (rebuilt on the next sample).
func refresh(f: FarmSite) -> void:
	_grids.erase(f.id)


func _touches(f: FarmSite, x: float, z: float) -> bool:
	if f.covers(x, z):
		return true
	var local := Vector2(x - f.centre.x, z - f.centre.z).rotated(-f.yaw)
	return f.on_ramp(local)


func _side(f: FarmSite) -> int:
	return ceili(f.footprint / CELL)


func _grid(f: FarmSite) -> PackedFloat32Array:
	var have: Variant = _grids.get(f.id)
	if have != null and int(have[0]) == f.broken_version:
		return have[1]
	var n := _side(f)
	var half := f.footprint * 0.5
	var grid := PackedFloat32Array()
	grid.resize(n * n)
	var l := f.layout()
	if l != null:
		for seg in l.segments:
			if f.broken.has(seg.index):
				continue
			var grow := FENCE_GROW if seg.kind in [&"fence", &"pen_fence", &"pen_gate"] else 0.0
			for box in seg.boxes:
				if box.position.y >= OVERHEAD:
					continue
				var i0 := clampi(floori((box.position.x - grow + half) / CELL), 0, n - 1)
				var i1 := clampi(floori((box.end.x + grow + half) / CELL), 0, n - 1)
				var j0 := clampi(floori((box.position.z - grow + half) / CELL), 0, n - 1)
				var j1 := clampi(floori((box.end.z + grow + half) / CELL), 0, n - 1)
				for j in range(j0, j1 + 1):
					for i in range(i0, i1 + 1):
						grid[j * n + i] = maxf(grid[j * n + i], box.end.y)
	_grids[f.id] = [f.broken_version, grid]
	return grid


func _reindex() -> void:
	_index.clear()
	_version = sites.version
	for f in sites.known():
		var reach := f.footprint * 0.5 * sqrt(2.0) + FarmSite.RAMP_MAX
		var lo := Vector2i(floori((f.centre.x - reach) / INDEX_CELL), floori((f.centre.z - reach) / INDEX_CELL))
		var hi := Vector2i(floori((f.centre.x + reach) / INDEX_CELL), floori((f.centre.z + reach) / INDEX_CELL))
		for cx in range(lo.x, hi.x + 1):
			for cz in range(lo.y, hi.y + 1):
				var key := Vector2i(cx, cz)
				if not _index.has(key):
					_index[key] = []
				(_index[key] as Array).append(f)

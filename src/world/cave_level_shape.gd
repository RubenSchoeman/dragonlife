class_name CaveLevelShape
extends TerrainShape
## A cave test level (`--cavelevel[=<n>]`, or `CAVE_LEVEL := <n>` in a
## scenario): solid rock under a flat, bare surface, with one cave system
## made from its number n (CaveLevelLayout): a hub cavern, caverns and
## chambers joined by tunnels of four widths, a pit, small dens and a shaft
## up to the surface. Level n is the world with seed SEED_BASE - n, so the
## seed alone tells every peer which caves to make (rule 2). See
## docs/design/cave_level.md. TerrainGraphBuilder makes the same shape for
## the voxels; change both.

## Level n has the world seed SEED_BASE - n (n >= 1).
const SEED_BASE := -1000
## Height of the flat surface over the caves (m).
const SURFACE := 80.0
## Period of the noise that makes the walls wander (m).
const WOBBLE_PERIOD := 9.0
## Rooms and tunnels farther than this from a point (m, a bound on their
## SDF) are skipped by `caves_sdf`; values beyond it are clamped to it.
const FAR := 12.0

var layout: CaveLevelLayout
## Makes walls wander in and out (× CaveLevelLayout.WOBBLE × radius).
var wobble: ZN_FastNoiseLite
var _boxes: Array[AABB] = []


static func is_cave_seed(p_seed: int) -> bool:
	return p_seed <= SEED_BASE - 1


static func seed_of(level_number: int) -> int:
	return SEED_BASE - maxi(level_number, 1)


static func level_of(p_seed: int) -> int:
	return SEED_BASE - p_seed


func _init(p_seed: int = SEED_BASE - 1) -> void:
	super(p_seed)
	layout = CaveLevelLayout.new(level_of(p_seed))
	wobble = _noise(40, WOBBLE_PERIOD, 1)
	for r: Dictionary in layout.rooms:
		var radii: Vector3 = r["radii"] * (1.0 + CaveLevelLayout.WOBBLE)
		# The shell's value is the distance scaled by the smallest radius, so
		# it reaches FAR only this much farther out.
		var stretch := maxf(maxf(radii.x, radii.y), radii.z) / minf(minf(radii.x, radii.y), radii.z)
		_boxes.append(AABB(r["centre"] - radii, radii * 2.0).grow(FAR * stretch))
	for t: Dictionary in layout.tunnels:
		var rad := float(t["radius"]) * (1.0 + CaveLevelLayout.WOBBLE)
		var lo: Vector3 = (t["a"] as Vector3).min(t["b"]) - Vector3.ONE * rad
		var hi: Vector3 = (t["a"] as Vector3).max(t["b"]) + Vector3.ONE * rad
		_boxes.append(AABB(lo, hi - lo).grow(FAR))


## The one biome: the test level's (no plants, short grass on the surface).
static func biomes() -> BiomeSet:
	return TestLevelShape.biomes()


## A room's centre on its floor, or a tunnel's middle on its floor (for
## scenarios); Vector3.INF if there is none of that name.
func place_of(item_name: String) -> Vector3:
	var r := layout.find(item_name)
	if r.is_empty():
		return Vector3.INF
	if r.has("radii"):
		var c: Vector3 = r["centre"]
		return Vector3(c.x, float(r["floor"]), c.z)
	var mid: Vector3 = ((r["a"] as Vector3) + (r["b"] as Vector3)) * 0.5
	return Vector3(mid.x, mid.y - float(r["radius"]) * CaveLevelLayout.FLOOR_CUT, mid.z)


func sample(_x: float, _z: float) -> PackedFloat64Array:
	return PackedFloat64Array([SURFACE, TestLevelShape.TEMPERATURE - SURFACE * LAPSE, TestLevelShape.MOISTURE, 0.0, 0.0])


func sdf_with_height(x: float, y: float, z: float, h: float, _mouth: float) -> float:
	return maxf(y - h, -caves_sdf(x, y, z))


func cave_value(x: float, y: float, z: float, _h: float, _mouth: float) -> float:
	return -caves_sdf(x, y, z)


## Rooms as caverns, wide and grand tunnels as tunnels, crawl and narrow
## ones as noodles (so `cave find` works); the mask is 1 everywhere.
func cave_parts(x: float, y: float, z: float, _h: float, _mouth: float) -> PackedFloat64Array:
	var p := Vector3(x, y, z)
	var n := wobble.get_noise_3d(x, y, z)
	var out := PackedFloat64Array([-FAR, -FAR, -FAR, 1.0])
	for i in layout.rooms.size():
		if _boxes[i].has_point(p):
			out[CAVERN] = maxf(out[CAVERN], -room_sdf(layout.rooms[i], p, n))
	for i in layout.tunnels.size():
		if _boxes[layout.rooms.size() + i].has_point(p):
			var t: Dictionary = layout.tunnels[i]
			var k := TUNNEL if float(t["radius"]) >= 4.0 else NOODLE
			out[k] = maxf(out[k], -tunnel_sdf(t, p, n))
	return out


func find_water(_from: Vector2, _min_depth: float = 3.0, _lake: bool = false, _max_radius: float = 8000.0, _step: float = 64.0) -> Vector2:
	return Vector2.INF


## The spawn is in the hub.
func find_land(_from: Vector2, _max_radius: float = 8000.0, _step: float = 64.0) -> Vector2:
	var c: Vector3 = layout.rooms[0]["centre"]
	return Vector2(c.x, c.z)


## Inside the hub: its floor under (x, z); elsewhere the surface.
func spawn_height(x: float, z: float) -> float:
	var hub: Dictionary = layout.rooms[0]
	var y := (hub["centre"] as Vector3).y
	if sdf_at(x, y, z) <= 0.0:
		return SURFACE
	while y > float(hub["floor"]) - 6.0:
		if sdf_at(x, y - 0.25, z) <= 0.0:
			return y
		y -= 0.25
	return SURFACE


## All the caves (negative = air), at most FAR.
func caves_sdf(x: float, y: float, z: float) -> float:
	var p := Vector3(x, y, z)
	var n := NAN
	var d := FAR
	for i in layout.rooms.size():
		if _boxes[i].has_point(p):
			if is_nan(n):
				n = wobble.get_noise_3d(x, y, z)
			d = minf(d, room_sdf(layout.rooms[i], p, n))
	for i in layout.tunnels.size():
		if _boxes[layout.rooms.size() + i].has_point(p):
			if is_nan(n):
				n = wobble.get_noise_3d(x, y, z)
			d = minf(d, tunnel_sdf(layout.tunnels[i], p, n))
	return d


## A room at p with wobble noise n (negative = air): a stretched sphere cut
## flat at its floor.
static func room_sdf(r: Dictionary, p: Vector3, n: float) -> float:
	var c: Vector3 = r["centre"]
	var radii: Vector3 = r["radii"]
	var q := (p - c) / radii
	var shell := (q.length() - 1.0 - n * CaveLevelLayout.WOBBLE) * minf(minf(radii.x, radii.y), radii.z)
	return maxf(shell, float(r["floor"]) - p.y)


## A tunnel at p with wobble noise n (negative = air): a capsule, cut flat
## FLOOR_CUT × radius under its middle line where `flat`.
static func tunnel_sdf(t: Dictionary, p: Vector3, n: float) -> float:
	var a: Vector3 = t["a"]
	var ab: Vector3 = (t["b"] as Vector3) - a
	var s := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	var q := a + ab * s
	var radius := float(t["radius"])
	var tube := p.distance_to(q) - radius * (1.0 + n * CaveLevelLayout.WOBBLE)
	if not t["flat"]:
		return tube
	return maxf(tube, q.y - radius * CaveLevelLayout.FLOOR_CUT - p.y)

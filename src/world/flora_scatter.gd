class_name FloraScatter
extends RefCounted
## Decides where flora stands. Plain class: the same seed, cell and flora type
## give the same plants on every machine, so nothing needs to be networked or
## saved. See docs/design/world.md, "Flora".

## Side of a scatter cell in metres.
const CELL := 64.0
## Floats per plant in the returned arrays: x, y, z, yaw, scale.
const STRIDE := 5
## No plant stands within this of a castle's footprint (m).
const CASTLE_MARGIN := 2.0
## No plant within this of a farm's yard (its terrace wall) or of a field
## plot (m).
const FARM_MARGIN := 2.0
const PLOT_MARGIN := 0.5
## No plant within this of a road's drawn edge (verge included) (m).
const ROAD_MARGIN := 0.5


static func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL), floori(z / CELL))


## Plants of the given types in one cell. Returns flora id -> PackedFloat32Array
## of [x, y, z, yaw, scale] per plant (world coordinates). Types with no plants
## in the cell are left out. The result for one type does not depend on which
## other types are asked for.
## `castles`: the castles that may reach into the cell (`castles_for`);
## no plant stands on them. `farms` (`farms_for`): nor on farm yards and
## their field plots. Every machine must pass the same ones, as plants
## are known by their index in the cell (PlantHarvest).
## `trees` (`trees_for`): ancient trees whose foot may reach into the cell;
## no plant stands round their trunk and roots (AncientTreeShape.ground_reach).
## `roads` (`roads_for`): routed roads near the cell. A plant on one is kept
## in its place with scale 0 (gone), so plant indexes do not hang on which
## roads a machine has routed yet; readers skip scale-0 plants.
static func scatter(shape: TerrainShape, biomes: BiomeSet, flora: FloraSet, defs: Array[FloraDef], cell: Vector2i,
		castles: Array[CastleSite] = [], farms: Array[FarmSite] = [], roads: Array[RoadEdge] = [],
		trees: Array[AncientTreeSite] = []) -> Dictionary:
	var out := {}
	var road_bits := _road_segments(roads, Rect2(Vector2(cell) * CELL, Vector2(CELL, CELL)))
	var rng := RandomNumberGenerator.new()
	var origin := Vector2(cell) * CELL
	var placed := shape.placed_flora(cell)
	for def in defs:
		# Placed plants (the test level's) come first. A real world has
		# none, so its plant indexes (PlantHarvest keys) are unchanged.
		var fixed: PackedFloat32Array = placed.get(def.id, PackedFloat32Array())
		var plants := PackedFloat32Array()
		for i in range(0, fixed.size(), 3):
			var px := fixed[i]
			var pz := fixed[i + 1]
			plants.append_array(PackedFloat32Array([px, shape.height_at(px, pz) - def.sink * fixed[i + 2], pz, 0.0, fixed[i + 2]]))
		var densest := flora.max_density(def.id)
		if densest <= 0.0:
			if not plants.is_empty():
				out[def.id] = plants
			continue
		rng.seed = _seed_for(shape.world_seed, cell, def.id)
		var expected := densest * CELL * CELL / 10000.0
		var tries := int(expected)
		if rng.randf() < expected - tries:
			tries += 1
		for i in tries:
			# Always draw the same five numbers so plants do not depend on each other.
			var x := origin.x + rng.randf() * CELL
			var z := origin.y + rng.randf() * CELL
			var roll := rng.randf()
			var yaw := rng.randf() * TAU
			var size := lerpf(def.scale_min, def.scale_max, rng.randf())

			var s := shape.sample(x, z)
			var h := s[0]
			var biome := biomes.classify(h, s[1], s[2], s[3])
			if biome == null or roll * densest >= float(biome.flora.get(def.id, 0.0)):
				continue
			var water := TerrainShape.SEA_LEVEL - h
			if water > -0.3 and (def.max_water_depth <= 0.0 or water > def.max_water_depth):
				continue
			if shape.slope_at(x, z, h) > def.max_slope:
				continue
			if shape.sdf_with_height(x, h - 1.5, z, h, s[4]) > 0.0:
				continue  # cave mouth
			if _on_castle(castles, x, z) or _on_farm(farms, x, z) or _on_tree(trees, x, z):
				continue
			if not road_bits.is_empty() and _on_road(road_bits, x, z, _trunk_extra(def, size)):
				size = 0.0
			plants.append(x)
			plants.append(h - def.sink * size)
			plants.append(z)
			plants.append(yaw)
			plants.append(size)
		if not plants.is_empty():
			out[def.id] = plants
	return out


## Whether no plant (and no grass) grows at (x, z): on a castle, a farm,
## an ancient tree's foot or a road (`road_bits` from `road_segments`).
## The lists come from `castles_for` and the others. Also used by GrassMap.
static func is_blocked(castles: Array[CastleSite], farms: Array[FarmSite], trees: Array[AncientTreeSite],
		road_bits: PackedFloat32Array, x: float, z: float) -> bool:
	if _on_castle(castles, x, z) or _on_farm(farms, x, z) or _on_tree(trees, x, z):
		return true
	return not road_bits.is_empty() and _on_road(road_bits, x, z)


## The roads' drawn lines near `rect`, for `is_blocked`.
static func road_segments(roads: Array[RoadEdge], rect: Rect2) -> PackedFloat32Array:
	return _road_segments(roads, rect)


static func _seed_for(world_seed: int, cell: Vector2i, id: StringName) -> int:
	return (world_seed * 73856093) ^ (cell.x * 19349663) ^ (cell.y * 83492791) ^ (String(id).hash() * 2654435761)


## The ancient trees whose foot may reach into `cell` (none when `sites` is
## null). Works out tree cells: call on the main thread.
static func trees_for(sites: AncientTreeSites, cell: Vector2i) -> Array[AncientTreeSite]:
	if sites == null:
		return []
	var middle := (Vector2(cell) + Vector2(0.5, 0.5)) * CELL
	return sites.near(Vector3(middle.x, 0.0, middle.y), CELL * 0.75 + sites.max_ground_reach)


static func _on_tree(trees: Array[AncientTreeSite], x: float, z: float) -> bool:
	for t in trees:
		if Vector2(x - t.foot.x, z - t.foot.z).length() <= t.shape.ground_reach:
			return true
	return false


## The castles that may reach into `cell` (none when `sites` is null).
## Works out castle cells: call on the main thread.
static func castles_for(sites: CastleSites, cell: Vector2i) -> Array[CastleSite]:
	if sites == null:
		return []
	var out := sites.touching(Rect2(Vector2(cell) * CELL, Vector2(CELL, CELL)), CASTLE_MARGIN + CastleGround.RAMP_MAX)
	for c in out:
		c.layout()  # built here, not on a worker thread
	return out


## The farms whose yard or fields may reach into `cell` (none when `sites`
## is null), their plots laid. Works out castles and farms: call on the
## main thread.
static func farms_for(sites: FarmSites, cell: Vector2i) -> Array[FarmSite]:
	if sites == null:
		return []
	var out := sites.touching(Rect2(Vector2(cell) * CELL, Vector2(CELL, CELL)), sites.reach() + FARM_MARGIN)
	for f in out:
		sites.plots_of(f)  # laid here, not on a worker thread
	return out


## The routed roads (with a way) that may pass through `cell`. Unrouted
## ones are routed now when `route_now` (tests, the console), else asked
## of a worker and left out (see `routes_ready`). Call on the main thread.
static func roads_for(net: RoadNet, cell: Vector2i, route_now: bool = false) -> Array[RoadEdge]:
	var out: Array[RoadEdge] = []
	if net == null:
		return out
	for r in net.candidates(_road_rect(cell)):
		if not r.routed:
			if not route_now:
				net.request_route(r)
				continue
			net.route_of(r)
		if r.has_way():
			out.append(r)
	return out


## Whether every road that may pass through `cell` is routed; asks a worker
## for the rest. Call on the main thread.
static func routes_ready(net: RoadNet, cell: Vector2i) -> bool:
	if net == null:
		return true
	var all_routed := true
	for r in net.candidates(_road_rect(cell)):
		if not r.routed:
			net.request_route(r)
			all_routed = false
	return all_routed


## Does one piece of the slow lookups `routes_ready` needs in new land; true
## when none is left (RoadNet.prepare). Call on the main thread.
static func prepare_routes(net: RoadNet, cell: Vector2i) -> bool:
	return net == null or net.prepare(_road_rect(cell))


static func _road_rect(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(cell) * CELL, Vector2(CELL, CELL)).grow(RoadEdge.CASTLE_WIDTH * 0.5 + RoadMeshes.VERGE + ROAD_MARGIN)


## Flat segments of the roads' drawn lines near `rect`: [ax, az, bx, bz,
## reach] each.
static func _road_segments(roads: Array[RoadEdge], rect: Rect2) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for r in roads:
		var reach := r.width() * 0.5 + RoadMeshes.VERGE + ROAD_MARGIN
		var line := r.drawn_line()
		var box := rect.grow(reach)
		for i in line.size() - 1:
			var a := Vector2(line[i].x, line[i].z)
			var b := Vector2(line[i + 1].x, line[i + 1].z)
			if Rect2(a, Vector2.ZERO).expand(b).intersects(box, true):
				out.append_array([a.x, a.y, b.x, b.y, reach])
	return out


## How much further a giant tree keeps off a road (m), so its trunk does not
## stand in it; 0 for trees up to scale 3.
static func _trunk_extra(def: FloraDef, size: float) -> float:
	return maxf(size - 3.0, 0.0) * FloraFinder.TRUNK_RADIUS if def.climbable else 0.0


static func _on_road(bits: PackedFloat32Array, x: float, z: float, extra: float = 0.0) -> bool:
	var q := Vector2(x, z)
	for i in range(0, bits.size(), 5):
		var a := Vector2(bits[i], bits[i + 1])
		var ab := Vector2(bits[i + 2], bits[i + 3]) - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		if q.distance_squared_to(a + ab * t) <= (bits[i + 4] + extra) * (bits[i + 4] + extra):
			return true
	return false


## On a farm's yard (or by its terrace wall), its gate ramp or one of its
## field plots.
static func _on_farm(farms: Array[FarmSite], x: float, z: float) -> bool:
	for f in farms:
		var local := Vector2(x - f.centre.x, z - f.centre.z).rotated(-f.yaw)
		var half := f.footprint * 0.5 + FARM_MARGIN
		if absf(local.x) <= half and absf(local.y) <= half or f.on_ramp(local, FARM_MARGIN):
			return true
		for p in f.plots:
			var reach := p.size * 0.5 + PLOT_MARGIN
			if absf(local.x - p.local.x) <= reach and absf(local.y - p.local.z) <= reach:
				return true
	return false


## On a castle, near one, or on its gate ramp.
static func _on_castle(castles: Array[CastleSite], x: float, z: float) -> bool:
	for c in castles:
		if c.covers(x, z, CASTLE_MARGIN) or (c.covers(x, z, CastleGround.RAMP_MAX) and CastleGround.stand(c, x, z, -INF) > -INF):
			return true
	return false

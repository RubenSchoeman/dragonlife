class_name TerrainShape
extends RefCounted
## The shape of the world for one seed: noise fields and the formulas that turn
## them into ground height, climate and caves. Plain class (no scene tree).
##
## The same formulas are built as a voxel graph in `TerrainGraphBuilder`.
## Change both together and run tests/unit/test_terrain_graph.gd.
## See docs/design/world.md.

## Bump whenever the terrain, biome or flora formulas change: saves record
## it, and a save made with another version is refused (its edits would land
## on different ground).
const GENERATOR_VERSION := 2

const SEA_LEVEL := 0.0
const SEA_FLOOR := -70.0
const LAND_BASE := 10.0
const INLAND_LIFT := 10.0
const SWAMP_LEVEL := 1.5
const MOUNTAIN_HEIGHT := 340.0
const VOLCANO_BASE := 60.0
const VOLCANO_RIDGE := 200.0
const LAKE_BED := -7.0
## Temperature drop per metre of altitude (temperature is about -1..1).
const LAPSE := 1.0 / 700.0

## Caves (docs/design/caves.md): y is squashed so they run more sideways.
const CAVE_Y_SQUASH := 1.4
## No caves where the surface is below this (m) .. full from the second.
const CAVE_LAND_FROM := 4.0
const CAVE_LAND_TO := 20.0
## Caves fade out between these depths (m) below the surface.
const CAVE_DEEP_FROM := 160.0
const CAVE_DEEP_TO := 220.0
const CAVE_OFF := 50.0
## Cheese caverns: air where the noise is above the threshold.
const CHEESE_THRESHOLD := 0.33
## Caverns are squashed more: wide rooms, not shafts.
const CHEESE_Y_SQUASH := 2.4
const CHEESE_SCALE := 55.0
## Surface guard: caverns are pushed back by this (m) above these depths.
const CHEESE_GUARD := 40.0
const CHEESE_GUARD_FROM := 12.0
const CHEESE_GUARD_TO := 30.0
## Pillars: rock again in a cavern where the 2D pillar noise is above this.
const PILLAR_THRESHOLD := 0.55
const PILLAR_SCALE := 40.0
## Spaghetti tunnels: two noises near zero; the radius wanders min..max.
const TUNNEL_RADIUS_MIN := 0.1
const TUNNEL_RADIUS_MAX := 0.2
const TUNNEL_SCALE := 60.0
## Noodle passages: thin tubes from NOODLE_FROM (m) down.
const NOODLE_RADIUS := 0.07
const NOODLE_SCALE := 15.0
const NOODLE_FROM := 4.0
const NOODLE_TO := 8.0
## Indices into `cave_parts()`.
enum { TUNNEL, NOODLE, CAVERN, MASK }

var world_seed: int

var continent: ZN_FastNoiseLite
var mountain: ZN_FastNoiseLite
var ridge: ZN_FastNoiseLite
var hills: ZN_FastNoiseLite
var temperature: ZN_FastNoiseLite
var moisture: ZN_FastNoiseLite
var volcanic: ZN_FastNoiseLite
var lake: ZN_FastNoiseLite
var cave_a: ZN_FastNoiseLite
var cave_b: ZN_FastNoiseLite
var cave_width: ZN_FastNoiseLite
var noodle_a: ZN_FastNoiseLite
var noodle_b: ZN_FastNoiseLite
var cheese: ZN_FastNoiseLite
var pillar: ZN_FastNoiseLite


func _init(p_seed: int = 1) -> void:
	world_seed = p_seed
	continent = _noise(1, 3000.0, 4)
	mountain = _noise(2, 2500.0, 2)
	ridge = _noise(3, 1600.0, 4, ZN_FastNoiseLite.FRACTAL_RIDGED)
	hills = _noise(4, 300.0, 4)
	temperature = _noise(5, 4000.0, 2)
	moisture = _noise(6, 3000.0, 2)
	volcanic = _noise(7, 3500.0, 2)
	lake = _noise(8, 500.0, 2)
	cave_a = _noise(9, 120.0, 2)
	cave_b = _noise(10, 120.0, 2)
	cheese = _noise(11, 170.0, 2)
	cave_width = _noise(12, 200.0, 1)
	noodle_a = _noise(13, 45.0, 1)
	noodle_b = _noise(14, 45.0, 1)
	pillar = _noise(15, 30.0, 1)


func _noise(salt: int, period: float, octaves: int, fractal: int = ZN_FastNoiseLite.FRACTAL_FBM) -> ZN_FastNoiseLite:
	var n := ZN_FastNoiseLite.new()
	n.seed = (world_seed * 1000003 + salt * 7919) & 0x7fffffff
	n.noise_type = ZN_FastNoiseLite.TYPE_OPEN_SIMPLEX_2
	n.period = period
	n.fractal_type = fractal
	n.fractal_octaves = octaves
	return n


## Returns [height, effective temperature, moisture, volcanic 0..1,
## cave-mouth zone 0..1] at (x, z).
func sample(x: float, z: float) -> PackedFloat64Array:
	var c := continent.get_noise_2d(x, z)
	var m := mountain.get_noise_2d(x, z)
	var t := temperature.get_noise_2d(x, z)
	var w := moisture.get_noise_2d(x, z)

	var land := smoothstep(-0.4, 0.05, c)
	var inland := smoothstep(0.05, 0.45, c)
	var dry := smoothstep(0.1, 0.4, t) * (1.0 - smoothstep(-0.35, -0.05, w))
	var wetlow := smoothstep(0.15, 0.4, w) * (1.0 - smoothstep(0.0, 0.3, m))
	var volc := smoothstep(0.2, 0.55, volcanic.get_noise_2d(x, z)) * inland
	var mount := smoothstep(-0.05, 0.45, m) * inland
	var rough := maxf(1.0 - dry * 0.6 - wetlow * 0.8, 0.15)

	var base := lerpf(SEA_FLOOR, LAND_BASE, land) + inland * INLAND_LIFT
	base = lerpf(base, SWAMP_LEVEL, wetlow * inland)
	var r01 := ridge.get_noise_2d(x, z) * 0.5 + 0.5
	var h := base
	var hill := hills.get_noise_2d(x, z)
	h += hill * (5.0 + land * 20.0) * rough
	h += mount * (r01 * r01) * ((1.0 - wetlow * 0.6) * MOUNTAIN_HEIGHT)
	h += volc * (VOLCANO_BASE + r01 * VOLCANO_RIDGE)
	var basin := smoothstep(0.35, 0.55, lake.get_noise_2d(x, z)) * inland * (1.0 - smoothstep(30.0, 70.0, h))
	h = lerpf(h, LAKE_BED, basin)

	return PackedFloat64Array([h, t - maxf(h, 0.0) * LAPSE, w, volc, smoothstep(0.25, 0.45, hill)])


## Plants standing in fixed spots in one FloraScatter cell, besides the
## scattered ones: flora id -> PackedFloat32Array of [x, z, scale] per
## plant. None in a real world; the test level has some.
func placed_flora(_cell: Vector2i) -> Dictionary:
	return {}


## Ancient trees in fixed spots instead of the seed's rolls (AncientTreeSites):
## [{"id": kind, "at": Vector2 (x, z), "yaw": float}], at most one per
## AncientTreeSites cell. None in a real world (empty: the seed decides);
## the test level has one of each kind.
func placed_ancient_trees() -> Array[Dictionary]:
	return []


## Castles in fixed spots: [{"style": castle def id, "at": Vector2 (x, z),
## "yaw": float, "layout_seed": int}], at most one per CastleSites cell
## (2500 m). They pass CastleSites.try_spot as a rolled one must; their farms
## and roads follow from them by the usual rules. None in a real world; the
## test level has a castle and a fort (docs/design/test_level_castle.md).
func placed_castles() -> Array[Dictionary]:
	return []


## Wild dragons' territories in fixed spots, used where rolls_sites() is false:
## [{"lair": Vector2 (x, z), "species": dragon id, "stage": stage id,
## "brain_seed": int}], at most one per Territories cell (768 m). None in a
## real world (empty: the seed decides).
func placed_territories() -> Array[Dictionary]:
	return []


## Whether castles (and so their farms and roads) and wild dragons'
## territories are rolled from the seed. A real world: yes. The test level:
## no; its zones of real biomes (the plains patches) must not grow a castle
## or a lair by chance. Placed castles stand all the same.
func rolls_sites() -> bool:
	return true


## Ground height (before caves and digging) at (x, z).
func height_at(x: float, z: float) -> float:
	return sample(x, z)[0]


## Depth of water above the ground at (x, z); 0 on dry land.
func water_depth_at(x: float, z: float) -> float:
	return maxf(SEA_LEVEL - height_at(x, z), 0.0)


## True if `pos` is inside the sea or a lake (open water below sea level).
func is_in_water(pos: Vector3) -> bool:
	return pos.y < SEA_LEVEL and height_at(pos.x, pos.z) < SEA_LEVEL


## Nearest water at least `min_depth` deep to `from` (x, z). With `lake` set,
## only water with land 500 m away on all four sides counts. Returns
## Vector2.INF if nothing is found within `max_radius`.
func find_water(from: Vector2, min_depth: float = 3.0, lake: bool = false, max_radius: float = 8000.0, step: float = 64.0) -> Vector2:
	for ring in int(max_radius / step) + 1:
		for p in _ring_points(ring):
			var pos := from + Vector2(p) * step
			if water_depth_at(pos.x, pos.y) < min_depth:
				continue
			if not lake:
				return pos
			var enclosed := true
			for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
				if height_at(pos.x + d.x * 500.0, pos.y + d.y * 500.0) < 3.0:
					enclosed = false
			if enclosed:
				return pos
	return Vector2.INF


## Signed distance-like value of the generated terrain: negative = solid.
func sdf_at(x: float, y: float, z: float) -> float:
	var s := sample(x, z)
	return sdf_with_height(x, y, z, s[0], s[4])


## Same as `sdf_at` when the ground height and cave-mouth zone (`sample()[0]`
## and `[4]`) at (x, z) are already known. Tunnels and noodles only break
## through the surface inside cave-mouth zones; elsewhere they stay a few
## metres down. Caverns never reach the surface (docs/design/caves.md).
func sdf_with_height(x: float, y: float, z: float, h: float, mouth: float) -> float:
	return maxf(y - h, cave_value(x, y, z, h, mouth))


## The caves alone (positive = air), before the ground's surface is applied.
func cave_value(x: float, y: float, z: float, h: float, mouth: float) -> float:
	var p := cave_parts(x, y, z, h, mouth)
	return maxf(maxf(p[TUNNEL], p[NOODLE]), p[CAVERN]) - (1.0 - p[MASK]) * CAVE_OFF


## Each kind of cave on its own at a point (indices TUNNEL, NOODLE, CAVERN;
## positive = air in that kind, before the mask's offset) and the mask (MASK,
## 0 no caves .. 1). `cave_value` combines them.
func cave_parts(x: float, y: float, z: float, h: float, mouth: float) -> PackedFloat64Array:
	var depth := h - y
	var mask := smoothstep(CAVE_LAND_FROM, CAVE_LAND_TO, h) * (1.0 - smoothstep(CAVE_DEEP_FROM, CAVE_DEEP_TO, depth))
	var yq := y * CAVE_Y_SQUASH
	# Spaghetti tunnels.
	var open := lerpf(smoothstep(3.0, 12.0, depth), 1.0, mouth)
	var a := cave_a.get_noise_3d(x, yq, z)
	var b := cave_b.get_noise_3d(x, yq, z)
	var radius := lerpf(TUNNEL_RADIUS_MIN, TUNNEL_RADIUS_MAX, cave_width.get_noise_2d(x, z) * 0.5 + 0.5)
	var tunnel := (mask * open * radius - sqrt(a * a + b * b)) * TUNNEL_SCALE
	# Noodle passages.
	var nopen := lerpf(smoothstep(NOODLE_FROM, NOODLE_TO, depth), 1.0, mouth)
	var na := noodle_a.get_noise_3d(x, yq, z)
	var nb := noodle_b.get_noise_3d(x, yq, z)
	var noodle := (mask * nopen * NOODLE_RADIUS - sqrt(na * na + nb * nb)) * NOODLE_SCALE
	# Cheese caverns with pillars, kept off the surface.
	var room := (cheese.get_noise_3d(x, y * CHEESE_Y_SQUASH, z) - CHEESE_THRESHOLD) * CHEESE_SCALE \
			- (1.0 - smoothstep(CHEESE_GUARD_FROM, CHEESE_GUARD_TO, depth)) * CHEESE_GUARD
	room = minf(room, (PILLAR_THRESHOLD - pillar.get_noise_2d(x, z)) * PILLAR_SCALE)
	return PackedFloat64Array([tunnel, noodle, room, mask])


## Height a player spawns at over (x, z): the ground, or the sea's surface.
## CaveLevelShape spawns in its hub.
func spawn_height(x: float, z: float) -> float:
	return maxf(height_at(x, z), SEA_LEVEL)


## Slope of the ground at (x, z) as rise over run (0 = flat, 1 = 45 degrees).
func slope_at(x: float, z: float, h: float) -> float:
	var dx := height_at(x + 2.0, z) - h
	var dz := height_at(x, z + 2.0) - h
	return sqrt(dx * dx + dz * dz) * 0.5


## Nearest spot to `from` (x, z) that is dry, fairly low land. Searches outward
## on a square spiral; returns `from` if nothing is found within `max_radius`.
func find_land(from: Vector2, max_radius: float = 8000.0, step: float = 64.0) -> Vector2:
	var rings := int(max_radius / step)
	for ring in rings + 1:
		for p in _ring_points(ring):
			var pos := from + Vector2(p) * step
			var h := height_at(pos.x, pos.y)
			if h > 6.0 and h < 60.0:
				return pos
	return from


## Grid points on the edge of the square of half-size `ring` (ring 0 = centre).
static func _ring_points(ring: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if ring == 0:
		out.append(Vector2i.ZERO)
		return out
	for i in range(-ring, ring):
		out.append(Vector2i(i, -ring))
		out.append(Vector2i(ring, i))
		out.append(Vector2i(-i, ring))
		out.append(Vector2i(-ring, -i))
	return out

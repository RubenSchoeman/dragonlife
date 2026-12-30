class_name TestLevelShape
extends TerrainShape
## The test level (`--testlevel`, or `TEST_LEVEL := true` in a scenario): flat
## open ground with a few blocks to try movement and abilities on, before the
## real world. No caves, no castles or farms, no scattered plants: a bare
## biome with a desert patch for nests, one pool, and a few plants set in
## fixed spots. The world is the one with seed `SEED`, so the seed alone
## tells every peer which terrain to make (rule 2). See
## docs/design/test_level.md.
##
## The layout round the spawn point (0, GROUND, 0), forward is -Z (north):
##   north   WALL: a long climbing wall, 20 m high
##   east    PILLAR: a square column, 25 m high (climb round its corners)
##   south   ROOF: a back wall holding a slab 8 m up (climb under a roof)
##   west    STEPS: blocks 1, 2, 4 and 8 m high in a row
##   far west RAMPS: slopes of 30° and 50°, and a rocky 40° hill
##   further south POOL: shore, shallows and a deep part (water)
##   far east DESERT: a patch where fire dragons may nest
##   north-east GARDEN: a few of each plant; north-west a lone oak
##   1 km south GROVE: pines and bushes to burn
##   1 km south-west ARBORETUM: one of each kind of tree
## TerrainGraphBuilder makes the same shape for the voxels; change both.

## The world seed that means the test level.
const SEED := -1
## Height of the open ground (m).
const GROUND := 12.0
## Blocks reach this far down into the ground (m), so their feet are solid.
const SINK := 4.0
## Each block: centre (x, z), half size (x, z), and its bottom and top over
## GROUND (m).
const BLOCKS: Array[Dictionary] = [
	{"name": "wall", "centre": Vector2(0.0, -30.0), "half": Vector2(20.0, 3.0), "from": 0.0, "to": 20.0},
	{"name": "pillar", "centre": Vector2(30.0, 0.0), "half": Vector2(2.5, 2.5), "from": 0.0, "to": 25.0},
	{"name": "roof_wall", "centre": Vector2(0.0, 40.0), "half": Vector2(12.0, 1.5), "from": 0.0, "to": 10.0},
	{"name": "roof", "centre": Vector2(0.0, 31.0), "half": Vector2(12.0, 10.0), "from": 8.0, "to": 10.0},
	{"name": "step_1", "centre": Vector2(-25.0, -12.0), "half": Vector2(3.0, 3.0), "from": 0.0, "to": 1.0},
	{"name": "step_2", "centre": Vector2(-25.0, -4.0), "half": Vector2(3.0, 3.0), "from": 0.0, "to": 2.0},
	{"name": "step_4", "centre": Vector2(-25.0, 4.0), "half": Vector2(3.0, 3.0), "from": 0.0, "to": 4.0},
	{"name": "step_8", "centre": Vector2(-25.0, 12.0), "half": Vector2(3.0, 3.0), "from": 0.0, "to": 8.0},
	# Rocks on `hill_40`, standing 0.6 m out of its slope (its top at x is
	# (x + 62) × tan 40° = (x + 62) × 0.8391 over GROUND): rough steep
	# ground, where the dragon used to grab a rock for a moment and turn.
	{"name": "hill_rock_1", "centre": Vector2(-58.0, 35.0), "half": Vector2(0.6, 1.5), "from": 2.76, "to": 3.96},
	{"name": "hill_rock_2", "centre": Vector2(-54.0, 37.0), "half": Vector2(0.6, 1.5), "from": 6.11, "to": 7.31},
	{"name": "hill_rock_3", "centre": Vector2(-50.0, 35.5), "half": Vector2(0.6, 1.5), "from": 9.47, "to": 10.67},
	{"name": "hill_rock_4", "centre": Vector2(-46.0, 36.5), "half": Vector2(0.6, 1.5), "from": 12.83, "to": 14.03},
]
## Each ramp: a block whose top rises toward +X at `slope` (rad) from its
## west edge, cut off at `to`.
const RAMPS: Array[Dictionary] = [
	{"name": "ramp_30", "centre": Vector2(-52.0, -12.0), "half": Vector2(10.0, 6.0), "slope": PI / 6.0, "to": 12.0},
	{"name": "ramp_50", "centre": Vector2(-52.0, 12.0), "half": Vector2(10.0, 6.0), "slope": PI * 50.0 / 180.0, "to": 24.0},
	{"name": "hill_40", "centre": Vector2(-52.0, 36.0), "half": Vector2(10.0, 6.0), "slope": PI * 40.0 / 180.0, "to": 16.8},
]
## The bare biome's climate (it matches no real biome).
const TEMPERATURE := 0.2
const MOISTURE := 0.0
## The pool: round, its ground height (m) set by the distance from its
## centre (m), straight between these points: a flat bed 10 m under the
## sea level, a steep side up to the shallows (1.5 m deep), the shallows
## to the waterline, and a shore up to the open ground. Water is the sea
## plane (TerrainShape.SEA_LEVEL), so it fills the pool and nothing else.
const POOL_CENTRE := Vector2(0.0, 130.0)
## A second pool of the same profile 200 m south of the great oak (the
## ancient trees' row): water for a nest in its crown.
const TREE_POOL_CENTRE := Vector2(0.0, -2400.0)
## An oasis just north of the desert patch: its water reaches into the
## patch, so a fire nest there has water within NestSites.WATER_RANGE.
const OASIS_CENTRE := Vector2(240.0, 100.0)
const POOL_CENTRES: Array[Vector2] = [POOL_CENTRE, TREE_POOL_CENTRE, OASIS_CENTRE]
const POOL_PROFILE: Array[Vector2] = [Vector2(20.0, -10.0), Vector2(26.0, -1.5), Vector2(36.0, 0.5), Vector2(58.0, GROUND)]
## Patches of other climate, each classified by the real rule
## (BiomeSet.classify) into the biome named: x/z rectangle (centre, half
## size) and its temperature and moisture. The desert patch is warm and dry:
## a fire dragon's home, so `nest spot` finds a nest there (water: the
## oasis on its north edge). The plains patch holds the great oak and the
## tree pool: an earth (or any plains) dragon's land for a nest in its crown.
## A zone's biome copy matches only its zone's moisture (biomes()), so give
## each zone a moisture of its own, apart from MOISTURE by 0.1 or more.
const ZONES: Array[Dictionary] = [
	{"name": "desert", "centre": Vector2(240.0, 0.0), "half": Vector2(60.0, 60.0), "temperature": 0.4, "moisture": -0.5},
	{"name": "plains", "centre": Vector2(0.0, -2550.0), "half": Vector2(400.0, 400.0), "temperature": 0.2, "moisture": 0.3},
	{"name": "plains", "centre": Vector2(2000.0, 1500.0), "half": Vector2(700.0, 700.0), "temperature": 0.2, "moisture": 0.3},
	{"name": "plains", "centre": Vector2(2300.0, -1200.0), "half": Vector2(600.0, 600.0), "temperature": 0.2, "moisture": 0.3},
]
## Castles (docs/design/test_level_castle.md): the big castle style east,
## over 2 km from the desert nest (no raids there) and under 3 km from the
## spawn (human players start at its gate); a fort north-east, a castle road
## from the castle and 1.4 km from the giant fir. Both in plains zones above.
## Their farms and roads are worked out by the usual rules.
const CASTLES: Array[Dictionary] = [
	{"style": &"castle", "at": Vector2(2000.0, 1500.0), "yaw": 0.0, "layout_seed": 1},
	{"style": &"fort", "at": Vector2(2300.0, -1200.0), "yaw": 0.0, "layout_seed": 1},
]
## One wild dragon's territory (Territories, scenario wild_dragon): an earth
## adult's lair 1.5 km west on the open ground, clear of the blocks, pools,
## nests, castles and the tree row, and more than Territories.DESPAWN_RADIUS
## from the spawn, so other scenarios with wild dragons on never meet it.
const TERRITORIES: Array[Dictionary] = [
	{"lair": Vector2(-1500.0, 0.0), "species": &"earth", "stage": &"adult", "brain_seed": 1},
]
## How far from its zone's moisture a zone's biome copy still matches.
const ZONE_MOISTURE_BAND := 0.05
## Plants in fixed spots (no scatter): flora id, (x, z), scale.
## FloraScatter adds them (`placed_flora`), so they are found, eaten,
## burnt and drawn as any plant. Reeds stand in the pool's shallows.
const PLANTS: Array[Dictionary] = [
	{"id": &"berry_bush", "at": Vector2(60.0, -70.0), "scale": 1.2},
	{"id": &"berry_bush", "at": Vector2(68.0, -70.0), "scale": 1.2},
	{"id": &"berry_bush", "at": Vector2(76.0, -70.0), "scale": 1.2},
	{"id": &"fire_pepper_bush", "at": Vector2(60.0, -80.0), "scale": 1.0},
	{"id": &"fire_pepper_bush", "at": Vector2(68.0, -80.0), "scale": 1.0},
	{"id": &"fire_pepper_bush", "at": Vector2(76.0, -80.0), "scale": 1.0},
	{"id": &"frost_berry_bush", "at": Vector2(60.0, -90.0), "scale": 1.0},
	{"id": &"frost_berry_bush", "at": Vector2(68.0, -90.0), "scale": 1.0},
	{"id": &"frost_berry_bush", "at": Vector2(76.0, -90.0), "scale": 1.0},
	{"id": &"crystal_outcrop", "at": Vector2(60.0, -100.0), "scale": 1.1},
	{"id": &"crystal_outcrop", "at": Vector2(68.0, -100.0), "scale": 1.1},
	{"id": &"crystal_outcrop", "at": Vector2(76.0, -100.0), "scale": 1.1},
	{"id": &"dry_bush", "at": Vector2(60.0, -110.0), "scale": 1.0},
	{"id": &"dry_bush", "at": Vector2(68.0, -110.0), "scale": 1.0},
	{"id": &"dry_bush", "at": Vector2(76.0, -110.0), "scale": 1.0},
	{"id": &"reed", "at": Vector2(31.5, 130.0), "scale": 1.2},
	{"id": &"reed", "at": Vector2(30.9, 136.0), "scale": 1.2},
	{"id": &"reed", "at": Vector2(30.9, 124.0), "scale": 1.2},
	{"id": &"oak", "at": Vector2(-70.0, -80.0), "scale": 2.2},
	# The grove (scenario wildfire), 1 km south, past the trees' draw distance
	# (FloraLayer.FAR_RADIUS) from the spawn, all in one flora cell. The first
	# pine (Scenario.placed_plant(&"pine")) is the one to light: a big one
	# (spread reach 8 m) with small pines 7.5 m beside it and beside-south of
	# it, out of the breath's cone from 9 m south of it (else the breath
	# lights them all and nothing is left to spread to), and two bushes.
	{"id": &"pine", "at": Vector2(30.0, 990.0), "scale": 3.0},
	{"id": &"pine", "at": Vector2(22.5, 990.0), "scale": 1.6},
	{"id": &"pine", "at": Vector2(37.5, 990.0), "scale": 1.6},
	{"id": &"pine", "at": Vector2(24.0, 994.5), "scale": 1.6},
	{"id": &"pine", "at": Vector2(36.0, 994.5), "scale": 1.6},
	{"id": &"bush", "at": Vector2(44.0, 1000.0), "scale": 1.0},
	{"id": &"bush", "at": Vector2(48.0, 1004.0), "scale": 1.0},
	# The arboretum (scenario tree_types), 1 km south-west, past the trees'
	# draw distance: one of each kind of tree, 24 m apart in three rows.
	{"id": &"redwood", "at": Vector2(-600.0, 900.0), "scale": 6.0},
	{"id": &"maple", "at": Vector2(-576.0, 900.0), "scale": 1.9},
	{"id": &"vine_oak", "at": Vector2(-552.0, 900.0), "scale": 2.4},
	{"id": &"birch", "at": Vector2(-528.0, 900.0), "scale": 2.0},
	{"id": &"poplar", "at": Vector2(-504.0, 900.0), "scale": 2.25},
	{"id": &"wild_cherry", "at": Vector2(-480.0, 900.0), "scale": 1.45},
	{"id": &"willow", "at": Vector2(-456.0, 900.0), "scale": 2.0},
	{"id": &"vine_cypress", "at": Vector2(-432.0, 900.0), "scale": 2.25},
	{"id": &"acacia", "at": Vector2(-600.0, 940.0), "scale": 1.65},
	{"id": &"joshua_tree", "at": Vector2(-576.0, 940.0), "scale": 1.4},
	{"id": &"mangrove", "at": Vector2(-552.0, 940.0), "scale": 1.6},
	{"id": &"stone_pine", "at": Vector2(-528.0, 940.0), "scale": 2.2},
	{"id": &"spruce", "at": Vector2(-504.0, 940.0), "scale": 2.0},
	{"id": &"frost_birch", "at": Vector2(-480.0, 940.0), "scale": 1.6},
	{"id": &"charred_pine", "at": Vector2(-456.0, 940.0), "scale": 2.15},
	{"id": &"ember_tree", "at": Vector2(-432.0, 940.0), "scale": 1.5},
	# (the older kinds that stand nowhere else here)
	{"id": &"palm", "at": Vector2(-600.0, 980.0), "scale": 1.75},
	{"id": &"snow_pine", "at": Vector2(-576.0, 980.0), "scale": 1.85},
	{"id": &"swamp_tree", "at": Vector2(-552.0, 980.0), "scale": 1.8},
	{"id": &"dead_tree", "at": Vector2(-528.0, 980.0), "scale": 1.8},
]
## Ancient trees, one of each kind, one per AncientTreeSites cell (1024 m):
## the great oak first and nearest, the others in a row east of it. All are
## past the terrain's view distance from the spawn (2048 m), so other
## scenarios never bake or load them; reach them with `tptree`.
const ANCIENT_TREES: Array[Dictionary] = [
	{"id": &"great_oak", "at": Vector2(0.0, -2600.0), "yaw": 0.0},
	{"id": &"elder_oak", "at": Vector2(1300.0, -2600.0), "yaw": 0.0},
	{"id": &"giant_fir", "at": Vector2(2300.0, -2600.0), "yaw": 0.0},
	{"id": &"banyan", "at": Vector2(3400.0, -2600.0), "yaw": 0.0},
	{"id": &"baobab", "at": Vector2(4400.0, -2600.0), "yaw": 0.0},
	{"id": &"bald_cypress", "at": Vector2(5400.0, -2600.0), "yaw": 0.0},
	{"id": &"ashen_giant", "at": Vector2(6500.0, -2600.0), "yaw": 0.0},
	{"id": &"elder_redwood", "at": Vector2(7600.0, -2600.0), "yaw": 0.0},
]
## Open ground, clear of everything above by 40 m or more (for scenarios).
const OPEN_GROUND := Vector2(100.0, 0.0)


static func is_test_seed(p_seed: int) -> bool:
	return p_seed == SEED


## The one biome: the plains, without plants or ancient trees, and short
## grass so nothing hides the dragon.
static func biome() -> BiomeDef:
	var plains := ContentRegistry.get_def("biomes", &"plains") as BiomeDef
	var b: BiomeDef = plains.duplicate() if plains != null else BiomeDef.new()
	b.id = &"test_level"
	b.display_name = "Test level"
	b.flora = {}
	b.ancient_tree = &""
	b.ancient_tree_chance = 0.0
	b.grass_height = 0.35
	b.grass_between_height = 0.2
	return b


## The bare biome and a bare copy of each zone's real biome (no plants,
## no ancient tree), so a zone counts as that biome for every rule. A copy
## matches only its zone's moisture (± ZONE_MOISTURE_BAND) and comes before
## the bare biome: the plains and forest match any climate the bare level
## has, and would otherwise take it all or tie with it.
static func biomes() -> BiomeSet:
	var defs: Array[BiomeDef] = [biome()]
	for zone in ZONES:
		var real := ContentRegistry.get_def("biomes", StringName(zone["name"])) as BiomeDef
		if real == null:
			continue
		var b: BiomeDef = real.duplicate()
		b.flora = {}
		b.ancient_tree = &""
		b.ancient_tree_chance = 0.0
		b.grass_height = minf(b.grass_height, 0.35)
		var m := float(zone["moisture"])
		b.moisture_min = maxf(b.moisture_min, m - ZONE_MOISTURE_BAND)
		b.moisture_max = minf(b.moisture_max, m + ZONE_MOISTURE_BAND)
		b.priority = mini(b.priority, defs[0].priority - 1)
		defs.append(b)
	return BiomeSet.new(defs)


## The zone at (x, z), or {}.
static func zone_at(x: float, z: float) -> Dictionary:
	for zone in ZONES:
		var c: Vector2 = zone["centre"]
		var half: Vector2 = zone["half"]
		if absf(x - c.x) <= half.x and absf(z - c.y) <= half.y:
			return zone
	return {}


## The pool's ground height at `d` m from its centre (GROUND outside it).
static func pool_height(d: float) -> float:
	var h := POOL_PROFILE[0].y
	for i in POOL_PROFILE.size() - 1:
		var a := POOL_PROFILE[i]
		var b := POOL_PROFILE[i + 1]
		h += clampf((d - a.x) / (b.x - a.x), 0.0, 1.0) * (b.y - a.y)
	return h


## Ground height at (x, z), the pools included (the blocks are not).
static func ground_at(x: float, z: float) -> float:
	var h := GROUND
	for c in POOL_CENTRES:
		h = minf(h, pool_height(Vector2(x, z).distance_to(c)))
	return h


## How far from the pool's centre the water is `depth` m deep (the pool's
## profile is highest at the rim), or -1 when it is never that deep.
static func pool_radius_at_depth(depth: float) -> float:
	var y := TerrainShape.SEA_LEVEL - depth
	if y < POOL_PROFILE[0].y:
		return -1.0
	for i in POOL_PROFILE.size() - 1:
		var a := POOL_PROFILE[i]
		var b := POOL_PROFILE[i + 1]
		if y <= b.y:
			return lerpf(a.x, b.x, (y - a.y) / (b.y - a.y))
	return -1.0


## The placed plants in one FloraScatter cell: flora id ->
## PackedFloat32Array of [x, z, scale] per plant.
static func plants_in(cell: Vector2i) -> Dictionary:
	var out := {}
	for p in PLANTS:
		var at: Vector2 = p["at"]
		if FloraScatter.cell_of(at.x, at.y) != cell:
			continue
		var arr: PackedFloat32Array = out.get(p["id"], PackedFloat32Array())
		arr.append_array(PackedFloat32Array([at.x, at.y, float(p["scale"])]))
		out[p["id"]] = arr
	return out


## Where the plants of one kind stand (on the ground), in table order.
static func plants_of(id: StringName) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p in PLANTS:
		if p["id"] == id:
			var at: Vector2 = p["at"]
			out.append(Vector3(at.x, ground_at(at.x, at.y), at.y))
	return out


## A named block or ramp's centre on top of the ground (for scenarios), or
## Vector3.INF.
static func place_of(block_name: String) -> Vector3:
	for b: Dictionary in BLOCKS + RAMPS:
		if b["name"] == block_name:
			var c: Vector2 = b["centre"]
			return Vector3(c.x, GROUND, c.y)
	return Vector3.INF


func sample(x: float, z: float) -> PackedFloat64Array:
	var zone := zone_at(x, z)
	var t: float = zone.get("temperature", TEMPERATURE)
	var w: float = zone.get("moisture", MOISTURE)
	return PackedFloat64Array([ground_at(x, z), t - GROUND * LAPSE, w, 0.0, 0.0])


func placed_flora(cell: Vector2i) -> Dictionary:
	return plants_in(cell)


func placed_ancient_trees() -> Array[Dictionary]:
	return ANCIENT_TREES


func rolls_sites() -> bool:
	return false


func placed_castles() -> Array[Dictionary]:
	return CASTLES


func placed_territories() -> Array[Dictionary]:
	return TERRITORIES


## (`h` already holds the pool.)
func sdf_with_height(x: float, y: float, z: float, h: float, _mouth: float) -> float:
	return minf(y - h, blocks_sdf(x, y, z))


func cave_value(_x: float, _y: float, _z: float, _h: float, _mouth: float) -> float:
	return -CAVE_OFF


func cave_parts(_x: float, _y: float, _z: float, _h: float, _mouth: float) -> PackedFloat64Array:
	return PackedFloat64Array([-1.0, -1.0, -1.0, 0.0])


## The nearest point of the pool at least `min_depth` deep (the pool is
## enclosed, so `lake` changes nothing).
func find_water(from: Vector2, min_depth: float = 3.0, _lake: bool = false, max_radius: float = 8000.0, _step: float = 64.0) -> Vector2:
	var r := pool_radius_at_depth(min_depth)
	if r < 0.0:
		return Vector2.INF
	var centre := POOL_CENTRES[0]
	for c in POOL_CENTRES:
		if c.distance_to(from) < centre.distance_to(from):
			centre = c
	var off := from - centre
	var at := from if off.length() <= r else centre + off.normalized() * r * 0.99
	return at if at.distance_to(from) <= max_radius else Vector2.INF


## The blocks and ramps alone (negative = solid).
static func blocks_sdf(x: float, y: float, z: float) -> float:
	var d := INF
	for b: Dictionary in BLOCKS:
		d = minf(d, _box(x, y, z, b["centre"], b["half"], GROUND + float(b["from"]), GROUND + float(b["to"])))
	for r: Dictionary in RAMPS:
		var c: Vector2 = r["centre"]
		var half: Vector2 = r["half"]
		var box := _box(x, y, z, c, half, GROUND - SINK, GROUND + float(r["to"]))
		d = minf(d, maxf(box, ramp_top(r, x, y)))
	return d


## How far over a ramp's sloping top a point is (m, + = above it).
static func ramp_top(r: Dictionary, x: float, y: float) -> float:
	var west := (r["centre"] as Vector2).x - (r["half"] as Vector2).x
	return (y - GROUND - (x - west) * tan(float(r["slope"]))) * cos(float(r["slope"]))


static func _box(x: float, y: float, z: float, c: Vector2, half: Vector2, bottom: float, top: float) -> float:
	var low := minf(bottom, GROUND - SINK) if bottom <= GROUND else bottom
	return maxf(maxf(maxf(x - c.x - half.x, c.x - half.x - x), maxf(z - c.y - half.y, c.y - half.y - z)),
			maxf(y - top, low - y))

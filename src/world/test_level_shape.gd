class_name TestLevelShape
extends TerrainShape
## The test level (`--testlevel`, or `TEST_LEVEL := true` in a scenario): flat
## open ground with a few blocks to try movement and abilities on, before the
## real world. No caves, no water, one bare biome (no trees, castles or
## farms). The world is the one with seed `SEED`, so the seed alone tells
## every peer which terrain to make (rule 2). See docs/design/test_level.md.
##
## The layout round the spawn point (0, GROUND, 0), forward is -Z (north):
##   north   WALL: a long climbing wall, 20 m high
##   east    PILLAR: a square column, 25 m high (climb round its corners)
##   south   ROOF: a back wall holding a slab 8 m up (climb under a roof)
##   west    STEPS: blocks 1, 2, 4 and 8 m high in a row
##   far west RAMPS: slopes of 30° and 50°, and a rocky 40° hill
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
## The bare biome's climate (any values: it is the only biome).
const TEMPERATURE := 0.2
const MOISTURE := 0.0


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


static func biomes() -> BiomeSet:
	var defs: Array[BiomeDef] = [biome()]
	return BiomeSet.new(defs)


## A named block or ramp's centre on top of the ground (for scenarios), or
## Vector3.INF.
static func place_of(block_name: String) -> Vector3:
	for b: Dictionary in BLOCKS + RAMPS:
		if b["name"] == block_name:
			var c: Vector2 = b["centre"]
			return Vector3(c.x, GROUND, c.y)
	return Vector3.INF


func sample(_x: float, _z: float) -> PackedFloat64Array:
	return PackedFloat64Array([GROUND, TEMPERATURE - GROUND * LAPSE, MOISTURE, 0.0, 0.0])


func sdf_with_height(x: float, y: float, z: float, h: float, _mouth: float) -> float:
	return minf(y - h, blocks_sdf(x, y, z))


func cave_value(_x: float, _y: float, _z: float, _h: float, _mouth: float) -> float:
	return -CAVE_OFF


func cave_parts(_x: float, _y: float, _z: float, _h: float, _mouth: float) -> PackedFloat64Array:
	return PackedFloat64Array([-1.0, -1.0, -1.0, 0.0])


func find_water(_from: Vector2, _min_depth: float = 3.0, _lake: bool = false, _max_radius: float = 8000.0, _step: float = 64.0) -> Vector2:
	return Vector2.INF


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

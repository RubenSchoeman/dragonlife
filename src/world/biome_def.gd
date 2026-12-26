class_name BiomeDef
extends Resource
## One biome, as data (`content/biomes/*.tres`). A place belongs to the first
## biome, in `priority` order, whose ranges all contain its values.
## See docs/design/world.md and docs/ADDING_CONTENT.md.

@export var id: StringName
@export var display_name := ""
## Lower numbers are checked first. The highest number is the fallback.
@export var priority := 50

@export_group("Where it occurs")
## Effective temperature (about -1 cold .. 1 hot; falls with altitude).
@export var temperature_min := -100.0
@export var temperature_max := 100.0
## Moisture (about -1 dry .. 1 wet).
@export var moisture_min := -100.0
@export var moisture_max := 100.0
## Ground height in metres relative to sea level.
@export var height_min := -100000.0
@export var height_max := 100000.0
## Volcanic value (0..1) must be at least this.
@export var volcanic_min := 0.0

@export_group("Look")
@export var ground_color := Color(0.4, 0.55, 0.3)
@export var cliff_color := Color(0.42, 0.4, 0.38)
## Faces steeper than this show the cliff colour. 1 = flat ground, 0 = a
## vertical wall; lower values keep the ground colour on steeper slopes.
@export_range(0.0, 1.0) var cliff_start := 0.65

@export_group("Flora")
## Flora id -> plants per hectare (100 m x 100 m).
@export var flora: Dictionary = {}

@export_group("Grass")
## Share of the full grass density (GrassRules.DENSITY blades per m²);
## 0 = no grass. Visual only (GrassLayer, docs/design/grass.md).
@export_range(0.0, 1.0) var grass_density := 0.0
## Blade height (m) before the random spread.
@export var grass_height := 0.45
## Colour at the root and at the tip (sRGB).
@export var grass_color := Color(0.18, 0.36, 0.12)
@export var grass_tip_color := Color(0.42, 0.6, 0.22)
## Patches (long grass in clumps): the patches' size in metres (the noise
## period; 0 = an even cover), the share of the ground they cover, and the
## grass between them as a share of the density and of the height (0, 0 =
## bare ground between). See GrassRules.patch.
@export var grass_patch_size := 0.0
@export_range(0.0, 1.0) var grass_patch_cover := 0.5
@export_range(0.0, 1.0) var grass_between_density := 0.0
@export_range(0.0, 1.0) var grass_between_height := 0.4

@export_group("Ancient tree")
## The kind of ancient tree that grows here (`content/ancient_trees`), or
## empty for none.
@export var ancient_tree: StringName
## Share of the ~1 km cells (AncientTreeSites.CELL) in this biome that get one.
@export_range(0.0, 1.0) var ancient_tree_chance := 0.0

@export_group("Sounds")
## Wildlife heard by day: sound id -> weight (how often it is picked).
@export var day_calls: Dictionary = {}
## Calls a minute by full day (birds), spread at random around the listener.
@export var day_call_rate := 0.0
## Wildlife heard at night: sound id -> weight.
@export var night_calls: Dictionary = {}
## Calls a minute in full night (insects, frogs, owls).
@export var night_call_rate := 0.0

# Colours in linear space, filled in by BiomeSet.
var ground_linear: Color
var cliff_linear: Color


func matches(height: float, temperature: float, moisture: float, volcanic: float) -> bool:
	return temperature >= temperature_min and temperature <= temperature_max \
			and moisture >= moisture_min and moisture <= moisture_max \
			and height >= height_min and height <= height_max \
			and volcanic >= volcanic_min

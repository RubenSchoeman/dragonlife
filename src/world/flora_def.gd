class_name FloraDef
extends Resource
## One kind of plant or rock, as data (`content/flora/*.tres`). Where it grows
## and how densely is set per biome in `BiomeDef.flora`.

@export var id: StringName
@export var display_name := ""
## Which mesh builder in `FloraMeshes` to use: conifer, broadleaf, palm,
## cactus, dead_tree, bush, berry_bush, rock, crystal or reed.
@export var kind: StringName = &"bush"
## Leaves (or the whole thing for rocks).
@export var color_primary := Color(0.2, 0.45, 0.2)
## Trunk or stem.
@export var color_secondary := Color(0.35, 0.25, 0.15)
@export var scale_min := 1.0
@export var scale_max := 1.5
## Drawn up to this distance in metres. Above 200 m it counts as a far (tree)
## type and is kept loaded much further out.
@export var draw_distance := 160.0
## Steepest ground it grows on, as rise over run (1 = 45 degrees).
@export var max_slope := 0.7
## Grows in water up to this depth in metres (0 = dry land only).
@export var max_water_depth := 0.0
## How far the base is sunk into the ground, in metres at scale 1.
@export var sink := 0.15
@export var casts_shadow := true

@export_group("Climbing")
## A dragon can cling to its trunk (trees).
@export var climbable := false
## How high up the trunk (m at scale 1) a dragon can hold on.
@export var trunk_height := 5.0

@export_group("Food")
## FoodDef id a dragon eats from this plant (held F at it), "" = not edible.
@export var food: StringName = &""
## Whole portions of that food one plant holds when full.
@export var servings := 1.0
## Seconds an eaten-bare plant takes to grow its food back.
@export var regrow_seconds := 300.0

@export_group("Material")
## ThingDef id a claw strike at this plant knocks off (dry grass, a stick),
## "" = none. See docs/design/nesting.md "Materials and comfort".
@export var gives: StringName = &""
## How many one plant holds when full.
@export var gives_count := 1.0
## Seconds a stripped plant takes to grow them back.
@export var gives_regrow_seconds := 600.0

@export_group("Fire")
## How readily it catches and passes on fire, 0–1 (0 = never: rocks and
## crystal; 1 = dry wood). See docs/design/abilities.md, "Wildfire".
@export_range(0.0, 1.0) var flammability := 0.0
## Seconds it burns before it is gone (a climbable tree leaves a charred
## trunk until it grows back).
@export var burn_seconds := 30.0

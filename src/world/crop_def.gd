class_name CropDef
extends Resource
## A field crop as data (content/crops/*.tres): how long each stage grows,
## which stages need watering, what a farmer harvests and what a dragon gets
## by eating it. Field plots go stubble → ploughed → sown → sprouting →
## growing → ripe (FieldRules). See docs/design/farms.md, "Phase 26".

## Plant shapes FieldMeshes can draw.
const SHAPES: Array[StringName] = [&"grain", &"leafy", &"root"]

@export var id: StringName
@export var display_name := ""

@export_group("Growth")
## In-game hours: sown → sprouting, sprouting → growing, growing → ripe.
@export var stage_hours := PackedFloat32Array([8.0, 16.0, 24.0])
## The growing stages (FieldRules.SOWN, SPROUTING, GROWING) that wait for
## a farmer's watering before they grow.
@export var water_stages := PackedInt32Array([FieldRules.SOWN, FieldRules.GROWING])
## Ripe and not harvested this long (in-game hours): it spoils to stubble.
@export var spoil_hours := 48.0

@export_group("Yield")
## What a farmer brings to the barn from a ripe plot (a good id; goods
## become GoodDefs in Phase 27) and how many units.
@export var yield_good: StringName = &""
@export var yield_amount := 4

@export_group("Food")
## The food a dragon gets eating the plot (a FoodDef id), and how many
## portions a ripe plot holds (a growing one half).
@export var food: StringName = &""
@export var portions := 8.0

@export_group("Look")
@export var shape: StringName = &"grain"
## Height (m) of a ripe plant; a growing one is about 60 % of it.
@export var height := 1.0
@export var color_green := Color(0.3, 0.55, 0.2)
@export var color_ripe := Color(0.85, 0.72, 0.3)


static func by_id(p_id: StringName) -> CropDef:
	return ContentRegistry.get_def("crops", p_id) as CropDef


## Hours the stage `stage` (SOWN, SPROUTING or GROWING) takes to grow.
func hours_of(stage: int) -> float:
	var i := stage - FieldRules.SOWN
	return stage_hours[i] if i >= 0 and i < stage_hours.size() else 0.0


## Whether `stage` waits for water before it grows.
func needs_water(stage: int) -> bool:
	return water_stages.has(stage)


## Hours from sowing to ripe when watered at once.
func total_hours() -> float:
	var t := 0.0
	for h in stage_hours:
		t += h
	return t


## What is wrong with the numbers (empty when all is well). The food id is
## checked by the registry.
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	var what := "crop %s" % id
	if stage_hours.size() != 3:
		out.append("%s: stage_hours needs 3 numbers (sown, sprouting, growing)" % what)
	for h in stage_hours:
		if h <= 0.0:
			out.append("%s: every stage takes over 0 hours" % what)
			break
	for s in water_stages:
		if s < FieldRules.SOWN or s > FieldRules.GROWING:
			out.append("%s: water_stages are sown (%d), sprouting or growing (%d)" % [what, FieldRules.SOWN, FieldRules.GROWING])
			break
	if spoil_hours <= 0.0:
		out.append("%s: spoil_hours must be over 0" % what)
	if yield_good == &"" or yield_amount < 1:
		out.append("%s: needs a yield_good and a yield_amount of 1 or more" % what)
	if portions <= 0.0:
		out.append("%s: portions must be over 0" % what)
	if not SHAPES.has(shape):
		out.append("%s: unknown shape '%s'" % [what, shape])
	if height <= 0.0:
		out.append("%s: height must be over 0" % what)
	return out

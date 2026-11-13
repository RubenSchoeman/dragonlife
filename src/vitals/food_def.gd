class_name FoodDef
extends Resource
## One kind of food as data (`content/foods/*.tres`). See docs/design/vitals.md
## and docs/design/fauna.md.

@export var id: StringName
@export var display_name := ""
## Food and water a whole item gives.
@export var food := 40.0
@export var water := 0.0
## Look: colour and rough size (m) of the lump.
@export var color := Color(0.6, 0.15, 0.12)
@export var size := 0.8


static func exists(wanted: StringName) -> bool:
	return ContentRegistry.has("foods", wanted)


## The food with this id, or null.
static func load_by_id(wanted: StringName) -> FoodDef:
	return ContentRegistry.get_def("foods", wanted) as FoodDef


## Ids of every food in `content/foods/`.
static func all_ids() -> PackedStringArray:
	return ContentRegistry.ids("foods")

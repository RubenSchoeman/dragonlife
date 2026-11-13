class_name FoodDef
extends Resource
## One kind of food as data (`content/foods/*.tres`). Placeholder until the
## content framework of Phase 6. See docs/design/vitals.md.

const CONTENT_DIR := "res://content/foods"

@export var id: StringName
@export var display_name := ""
## Food and water a whole item gives.
@export var food := 40.0
@export var water := 0.0
## Look: colour and rough size (m) of the lump.
@export var color := Color(0.6, 0.15, 0.12)
@export var size := 0.8


static func exists(wanted: StringName) -> bool:
	return ResourceLoader.exists(CONTENT_DIR.path_join(String(wanted) + ".tres"))


## The food with this id, or null.
static func load_by_id(wanted: StringName) -> FoodDef:
	var path := CONTENT_DIR.path_join(String(wanted) + ".tres")
	if not ResourceLoader.exists(path):
		return null
	return load(path) as FoodDef


## Ids of every food in `content/foods/`.
static func all_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for path in ContentFiles.list(CONTENT_DIR):
		out.append(path.get_file().get_basename())
	return out

class_name ThingDef
extends Resource
## A plain thing found in the land that is not eaten (`content/things/*.tres`):
## dry grass, a stick. Knocked off a plant (`FloraDef.gives`) with a claw
## strike, carried in the mouth like food, and brought to a nest as its
## material. See docs/design/nesting.md "Materials and comfort".

## How it is drawn: a bundle of grass or a stick.
const SHAPES: Array[StringName] = [&"bundle", &"stick"]

@export var id: StringName
@export var display_name := ""
## One of SHAPES.
@export var shape := &"bundle"
## Weight (kg).
@export var mass := 1.0
## Length (m) as drawn.
@export var size := 0.8
@export var color := Color(0.6, 0.52, 0.3)


static func exists(wanted: StringName) -> bool:
	return ContentRegistry.has("things", wanted)


## The thing with this id, or null.
static func load_by_id(wanted: StringName) -> ThingDef:
	return ContentRegistry.get_def("things", wanted) as ThingDef

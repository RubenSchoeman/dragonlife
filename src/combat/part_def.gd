class_name PartDef
extends Resource
## One kind of dragon part as data (`content/parts/*.tres`): a horn, a claw,
## a scale torn off a dead dragon. Which parts a species holds, and how
## many, is in its DragonDef (`parts`). See docs/design/npc_dragons.md
## "Dragon parts".

## What a part looks like, where on the body it sits and what the body
## loses when it is torn off.
const SHAPES: Array[StringName] = [&"horn", &"claw", &"scale"]

@export var id: StringName
@export var display_name := ""
## One of SHAPES.
@export var shape := &"horn"
## Weight (kg) of one from an adult (a smaller dragon's weigh less).
@export var mass := 5.0
## How much bigger than life the loose part is drawn (small parts must be
## seen in a mouth).
@export var size := 1.0
## What it is worth as a courtship gift to a wild dragon (interest, before
## the suitor's nest factor; a part of the wild dragon's own kind counts
## half). See docs/design/nesting.md, "Courtship with a wild dragon".
@export var gift_value := 0.1


static func exists(wanted: StringName) -> bool:
	return ContentRegistry.has("parts", wanted)


## The part with this id, or null.
static func load_by_id(wanted: StringName) -> PartDef:
	return ContentRegistry.get_def("parts", wanted) as PartDef

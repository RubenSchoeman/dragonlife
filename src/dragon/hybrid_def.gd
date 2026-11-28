class_name HybridDef
extends Resource
## A hybrid (Phase 31): what a dragon of two elements is (LineageRules).
## Its ability replaces its body species' own; its colours lean towards
## `tint`. One file per element pair in `content/hybrids/`.
## See docs/design/kin.md and docs/ADDING_CONTENT.md.

@export var id := &""
@export var display_name := ""
## The two elements (DragonDef.element), any order.
@export var elements: Array[StringName] = []
## Its ability (`content/abilities/`, a dragon's).
@export var ability := &""
## Colour its body, belly and wings lean towards, and how far (0..1).
@export var tint := Color(1, 1, 1)
@export var tint_share := 0.35


## Whether it is the hybrid of elements `a` and `b` (any order).
func is_of(a: StringName, b: StringName) -> bool:
	return elements.size() == 2 and ((elements[0] == a and elements[1] == b) or (elements[0] == b and elements[1] == a))

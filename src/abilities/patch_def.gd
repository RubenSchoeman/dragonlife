class_name PatchDef
extends Resource
## A ground patch an ability leaves on the world (Phase 31 part b): frost,
## ice, wet ground, mud, a lava pool, a steam cloud. One file per kind in
## `content/patches/`, named by `AbilityDef.patch` (laid on land) and
## `AbilityDef.water_patch` (laid on water). Fire keeps its own system
## (FireService). See docs/design/kin.md, "Part b".

## How it is drawn.
const LOOKS: Array[StringName] = [&"disc", &"ice", &"cloud", &"shards"]

@export var id := &""
@export var display_name := ""

@export_group("Size")
## Reach round its foot (m), and how high over the foot something is still
## in it (m; a cloud is tall).
@export var radius := 3.0
@export var height := 1.2
## How long it lasts (s); laying it again on itself makes it last longer.
@export var seconds := 30.0

@export_group("What it does")
## Speed factor for what walks or swims in it (1 = none).
@export var slow := 1.0
## Damage a second to what is in it.
@export var damage_per_second := 0.0
## Sets what is in it burning (as a wildfire's after-burn).
@export var burns := false
## No fire catches in it (wet ground).
@export var blocks_fire := false
## Puts out the fires where it is laid.
@export var douses := false
## Its slow is frost: a body in it is shown frozen.
@export var chills := false
## Patch ids it takes away where it is laid (lava melts ice).
@export var clears: Array[StringName] = []
## A solid floor at sea level that bodies walk on (ice). Only on water.
@export var walkable := false
## Hides what is in it from animals further than PatchField.HIDE_SEEN
## (a steam cloud).
@export var hides := false
## Flammable plants within this of its foot catch fire when it is laid
## (m; 0 = none: a lava pool).
@export var lights := 0.0

@export_group("Look")
## One of LOOKS.
@export var look := &"disc"
@export var color := Color(0.85, 0.93, 1.0, 0.6)
## How much it glows in the dark (0 = not; lava).
@export var glow := 0.0


## The patch with this id, or null.
static func load_by_id(wanted: StringName) -> PatchDef:
	return ContentRegistry.get_def("patches", wanted) as PatchDef


## What is wrong with it (the registry reports these).
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	var what := "patch %s" % id
	if not LOOKS.has(look):
		out.append("%s: unknown look '%s'" % [what, look])
	if radius <= 0.0 or radius > PatchField.CELL:
		out.append("%s: radius must be over 0 and at most %.0f m" % [what, PatchField.CELL])
	if seconds <= 0.0 or height <= 0.0:
		out.append("%s: seconds and height must be over 0" % what)
	if lights < 0.0 or glow < 0.0:
		out.append("%s: lights and glow must not be negative" % what)
	if slow <= 0.0 or slow > 1.0:
		out.append("%s: slow must be over 0 and at most 1" % what)
	return out

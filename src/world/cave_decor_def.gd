class_name CaveDecorDef
extends Resource
## A kind of cave decoration: stalactites, stalagmites, glowing crystals. One
## file per kind in `content/cave_decor/`. Placed from the seed by `CaveDecor`
## on cave floors or ceilings, drawn by `CaveDecorLayer`; nothing networked,
## saved or collided with. See docs/design/caves.md, "Decor".

## Where it grows.
const PLACES: Array[StringName] = [&"floor", &"ceiling"]
## How it is drawn: a long cone, or a cluster of pointed prisms.
const LOOKS: Array[StringName] = [&"spike", &"crystal"]

@export var id := &""
@export var display_name := ""
@export var place := &"floor"
@export var look := &"spike"

@export_group("Size")
## Length (m) along its axis, from base to tip.
@export var length_min := 1.0
@export var length_max := 4.0
## Base radius as a share of the length.
@export var thickness := 0.18
## Most it leans off straight up or down (radians).
@export var lean := 0.15

@export_group("How many")
## Share (0..1) of the cave floor or ceiling spots found in a cell that get one.
@export var chance := 0.3
## Only this deep (m below the land's surface).
@export var depth_min := 10.0
@export var depth_max := 220.0
## Only where the cave is at least this tall over the spot (m): no spikes
## filling a passage.
@export var clearance := 3.0

@export_group("Look")
@export var color := Color(0.45, 0.42, 0.38)
## Light it gives (0 = none): emission on the mesh and a pooled light near the camera.
@export var glow_energy := 0.0
@export var glow_color := Color(0.5, 0.8, 1.0)


## Problems with this definition (empty when fine), for the registry.
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	if place not in PLACES:
		out.append("%s: place %s is not one of %s" % [id, place, PLACES])
	if look not in LOOKS:
		out.append("%s: look %s is not one of %s" % [id, look, LOOKS])
	if length_min <= 0.0 or length_max < length_min:
		out.append("%s: bad length range" % id)
	return out

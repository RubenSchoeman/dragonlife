class_name CastleSite
extends RefCounted
## Where one castle stands: worked out by CastleSites from the seed, the same
## on every machine (never sent or saved; a castle's state is saved by its
## `id`). See docs/design/castles.md.

## The CastleSites cell it stands in.
var cell := Vector2i.ZERO
## Save and network key, from the cell ("4_-2").
var id := &""
## The middle of the footprint, on the plinth's top (x, z; y = `base`).
var centre := Vector3.ZERO
## Turn of the whole castle about the up axis (rad).
var yaw := 0.0
## Its style, picked by the biome's weights.
var def: CastleDef
## Side of the square footprint (m): the style's. The ground was checked
## over CastleSites.footprint (the biggest style's), so it fits.
var footprint := 0.0
## Lowest and highest ground under the footprint (m). The plinth's top is
## `base` (a little over `ground_high`); it reaches down below `ground_low`.
var ground_low := 0.0
var ground_high := 0.0
var base := 0.0
## Biome under the middle.
var biome := &""
## Seeds the castle's layout and garrison.
var layout_seed := 0
## Segment index -> true for its broken segments (runtime state on every
## machine: the server's CastleWallService sets it, clients get it by sync).
var broken := {}
var _layout: CastleLayout
var _rubble := {}  # segment index -> Array[AABB]


## Its walls, towers, gate and keep (worked out on first use).
func layout() -> CastleLayout:
	if _layout == null and def != null:
		_layout = CastleLayout.build(def, layout_seed)
	return _layout


## The rubble a broken segment leaves (CastleMeshes.rubble_boxes, cached).
func rubble(seg: CastleSegment) -> Array[AABB]:
	if not _rubble.has(seg.index):
		_rubble[seg.index] = CastleMeshes.rubble_boxes(seg, layout_seed)
	return _rubble[seg.index]


## Whether segment `index` has been broken.
func is_broken(index: int) -> bool:
	return broken.has(index)


## World point -> the castle's own frame.
func to_local(p: Vector3) -> Vector3:
	return transform().affine_inverse() * p


## The castle's frame in the world: CastleLayout's local points to world
## points. Local x and z turned by `yaw` as in `covers` (a turn of -yaw
## about the up axis).
func transform() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -yaw), centre)


## Whether (x, z) lies inside the footprint, widened by `margin` (m) each way.
func covers(x: float, z: float, margin: float = 0.0) -> bool:
	var local := Vector2(x - centre.x, z - centre.z).rotated(-yaw)
	var half := footprint * 0.5 + margin
	return absf(local.x) <= half and absf(local.y) <= half


func describe() -> String:
	return "%s %s (%s) at (%.0f, %.0f, %.0f), %.0f m, ground %.1f..%.1f" % [
			def.id if def != null else &"castle", id, biome, centre.x, centre.y, centre.z, footprint, ground_low, ground_high]

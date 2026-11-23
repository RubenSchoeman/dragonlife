class_name AncientTreeSite
extends RefCounted
## One ancient tree in the world (from `AncientTreeSites`, worked out from the
## seed; never sent or saved). See docs/design/ancient_trees.md.

var id: StringName
var cell: Vector2i
var def: AncientTreeDef
## The kind's body (shared by every tree of the kind).
var shape: AncientTreeShape
## The tree's foot: x, z of the trunk's axis, y a little under the lowest
## ground round the trunk.
var foot := Vector3.ZERO
## Turn round the trunk's axis (radians).
var yaw := 0.0
var biome: StringName


## `p` (world) in the tree's own frame.
func to_local(p: Vector3) -> Vector3:
	return (p - foot).rotated(Vector3.UP, -yaw)


## `p` (tree frame) in the world.
func to_world(p: Vector3) -> Vector3:
	return foot + p.rotated(Vector3.UP, yaw)


## Signed distance from `p` (world) to the tree: negative inside.
func sdf(p: Vector3) -> float:
	return shape.sdf(to_local(p))


## Whether `p` (world) is in the tree's crown (see AncientTreeShape.in_crown).
func in_crown(p: Vector3) -> bool:
	return shape.in_crown(to_local(p))


## The middle of the crown floor (world).
func crown_point() -> Vector3:
	return foot + Vector3(0.0, shape.crown_floor(), 0.0)


## Flat distance from the trunk's axis to `p` (world).
func flat_distance(p: Vector3) -> float:
	return Vector2(p.x - foot.x, p.z - foot.z).length()

class_name AncientTreeMesh
extends RefCounted
## Builds a closed mesh of an ancient tree's parts (AncientTreeShape), for
## baking into a `VoxelMeshSDF`: each capsule is a tapered cylinder with a
## ball at each end, each ellipsoid a stretched ball. Never drawn itself.
## See docs/design/ancient_trees.md.

const SIDES := 16
const BALL_SIDES := 20


static func build(shape: AncientTreeShape) -> ArrayMesh:
	var st := SurfaceTool.new()
	for part: Array in shape.parts:
		var a: Vector3 = part[1]
		if part[0] == AncientTreeShape.Kind.CAPSULE:
			var b: Vector3 = part[2]
			var cyl := CylinderMesh.new()
			cyl.height = a.distance_to(b)
			cyl.bottom_radius = part[3]
			cyl.top_radius = part[4]
			cyl.radial_segments = SIDES
			cyl.rings = 1
			st.append_from(cyl, 0, along(a, b))
			for end: Array in [[a, part[3]], [b, part[4]]]:
				st.append_from(_ball(end[1]), 0, Transform3D(Basis(), end[0]))
		else:
			st.append_from(_ball(1.0, BALL_SIDES), 0, Transform3D(Basis.from_scale(part[2]), a))
	return st.commit()


## A transform putting a mesh's y axis (centred on the origin) from `a` to `b`.
static func along(a: Vector3, b: Vector3) -> Transform3D:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	return Transform3D(Basis(x, y, z), (a + b) * 0.5)


static func _ball(radius: float, sides: int = SIDES) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = sides
	s.rings = sides / 2
	return s

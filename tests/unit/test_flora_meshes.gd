extends GutTest
## FloraMeshes: the solid shapes face outward (Godot's front faces wind
## clockwise; the other way round they are culled and a tree shows its inside).


## Flat normals of a mesh built by `fill`, with each triangle's middle.
func _faces(fill: Callable) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0xFFFFFFFF)
	fill.call(st)
	st.generate_normals()
	var arrays := st.commit_to_arrays()
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var out := []
	for i in range(0, v.size(), 3):
		out.append([(v[i] + v[i + 1] + v[i + 2]) / 3.0, n[i]])
	return out


func test_cone_faces_out_and_is_closed() -> void:
	var faces := _faces(func(st: SurfaceTool) -> void: FloraMeshes._cone(st, 1.0, 2.0, 3.0, 6, Color.WHITE))
	assert_eq(faces.size(), 12, "six sides and six base triangles")
	var inside := Vector3(0.0, 1.0 + 3.0 * 0.25, 0.0)
	var down := 0
	for f in faces:
		assert_gt((f[1] as Vector3).dot(f[0] - inside), 0.0, "every face points out of the cone")
		if (f[1] as Vector3).y < -0.99:
			down += 1
	assert_eq(down, 6, "the base faces down")


func test_prism_and_blob_face_out() -> void:
	for f in _faces(func(st: SurfaceTool) -> void: FloraMeshes._prism(st, Vector3.ZERO, Vector3(0, 3, 0), 0.4, 0.3, 5, Color.WHITE)):
		var p: Vector3 = f[0]
		assert_gt((f[1] as Vector3).dot(Vector3(p.x, 0.0, p.z)), 0.0, "a trunk's sides point out")
	for f in _faces(func(st: SurfaceTool) -> void: FloraMeshes._blob(st, Vector3(0, 4, 0), Vector3(2, 1.5, 2), Color.WHITE, 11)):
		assert_gt((f[1] as Vector3).dot(f[0] - Vector3(0, 4, 0)), 0.0, "a crown's faces point out")

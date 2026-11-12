extends GutTest

var def := DragonDef.new()
var rig := DragonRig.new(def)
var arrays := DragonMeshBuilder.build_arrays(rig, def)


func test_arrays_are_complete_triangles() -> void:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	assert_gt(verts.size(), 300)
	assert_eq(verts.size() % 3, 0)
	assert_eq((arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).size(), verts.size())
	assert_eq((arrays[Mesh.ARRAY_COLOR] as PackedColorArray).size(), verts.size())
	assert_eq((arrays[Mesh.ARRAY_BONES] as PackedInt32Array).size(), verts.size() * 4)
	assert_eq((arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array).size(), verts.size() * 4)


func test_stays_low_poly() -> void:
	assert_lt((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3, 800, "triangle count")


func test_every_vertex_follows_one_valid_bone() -> void:
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var bad := 0
	for i in range(0, bones.size(), 4):
		if bones[i] < 1 or bones[i] >= rig.bone_count() or weights[i] != 1.0:
			bad += 1
	assert_eq(bad, 0)


func test_normals_are_unit_length() -> void:
	var bad := 0
	for n in arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array:
		if absf(n.length() - 1.0) > 0.001:
			bad += 1
	assert_eq(bad, 0)


func test_size_matches_the_design() -> void:
	var box := AABB((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)[0], Vector3.ZERO)
	for v in arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array:
		box = box.expand(v)
	assert_between(box.size.z, 7.0, 11.0, "nose to tail")
	assert_between(box.size.x, 11.0, 16.0, "wingspan")
	assert_between(box.position.y, -0.05, 0.1, "feet on the ground")
	assert_almost_eq(box.get_center().x, 0.0, 0.001, "symmetric")


func test_builds_a_mesh_with_one_surface() -> void:
	var mesh := DragonMeshBuilder.build(rig, def)
	assert_eq(mesh.get_surface_count(), 1)

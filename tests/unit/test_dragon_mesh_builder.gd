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
	assert_lt((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3, 560, "triangle count")


func test_every_vertex_follows_one_or_two_valid_bones() -> void:
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var bad := 0
	for i in range(0, bones.size(), 4):
		var sum := weights[i] + weights[i + 1] + weights[i + 2] + weights[i + 3]
		if bones[i] < 1 or bones[i] >= rig.bone_count() or absf(sum - 1.0) > 0.0001 or weights[i + 2] != 0.0:
			bad += 1
		elif weights[i + 1] > 0.0 and (bones[i + 1] < 1 or bones[i + 1] >= rig.bone_count()):
			bad += 1
	assert_eq(bad, 0)


func test_legs_are_closed_in_every_pose() -> void:
	# Corners match only with the same bones and weights, so no pose opens a gap.
	assert_eq(DragonMeshBuilder.open_edges(arrays, DragonMeshBuilder.leg_bones(rig)), 0)


func test_the_whole_skin_is_closed() -> void:
	# Every piece (tube, prisms, spikes, two-sided sheets) is closed, so the
	# far level has no hole to see through anywhere.
	var every := PackedInt32Array()
	for i in rig.bone_count():
		every.append(i)
	assert_eq(DragonMeshBuilder.open_edges(arrays, every), 0)


func test_open_edges_finds_a_hole() -> void:
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var cut := arrays.duplicate()
	var verts := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	var leg := DragonMeshBuilder.leg_bones(rig)
	# Move one leg triangle's corner: its edges no longer meet their neighbours'.
	for i in verts.size():
		if leg.has(bones[i * 4]):
			verts[i] += Vector3(0.0, 0.05, 0.0)
			break
	cut[Mesh.ARRAY_VERTEX] = verts
	assert_gt(DragonMeshBuilder.open_edges(cut, leg), 0)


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

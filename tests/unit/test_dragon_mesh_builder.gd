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
	var parts := DragonMeshBuilder.build_parts(rig, def, {}, true)
	var plain := int(parts["plain_vertices"]) / 3
	assert_lt(plain + DragonMeshBuilder.scale_triangles(parts), 950, "triangles drawn near (small scales)")
	assert_lt(plain + DragonMeshBuilder.mid_scale_triangles(parts), 750, "triangles drawn at middle distance (bigger scales)")
	assert_lt(plain, 560, "triangles drawn far (no scales)")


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
	var parts := DragonMeshBuilder.build_parts(rig, def, {}, true)
	assert_eq(DragonMeshBuilder.open_edges(parts["arrays"], DragonMeshBuilder.leg_bones(rig), parts["plain_vertices"]), 0)


func test_the_whole_skin_is_closed() -> void:
	# Every piece (tube, prisms, spikes, two-sided sheets) is closed, so the
	# far level has no hole to see through anywhere.
	var every := PackedInt32Array()
	for i in rig.bone_count():
		every.append(i)
	var parts := DragonMeshBuilder.build_parts(rig, def, {}, true)
	assert_eq(DragonMeshBuilder.open_edges(parts["arrays"], every, parts["plain_vertices"]), 0)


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


func test_scales_come_last_and_leave_the_rest_alone() -> void:
	var with := DragonMeshBuilder.build_parts(rig, def, {}, true)
	var without := DragonMeshBuilder.build_parts(rig, def, {}, false)
	var plain: int = with["plain_vertices"]
	var bare: PackedVector3Array = without["arrays"][Mesh.ARRAY_VERTEX]
	assert_eq(plain, bare.size(), "the skin is the same with or without scales")
	assert_eq(DragonMeshBuilder.scale_triangles(without), 0)
	var scales := DragonMeshBuilder.scale_triangles(with)
	var mid := DragonMeshBuilder.mid_scale_triangles(with)
	assert_between(mid, 150, 260, "bigger scales: about two hundred (one triangle each)")
	assert_gt(scales, mid * 1.6, "the small near scales are many more")
	var verts: PackedVector3Array = with["arrays"][Mesh.ARRAY_VERTEX]
	assert_eq(verts.slice(0, plain), bare, "scales are appended after the skin")


func test_scales_are_symmetric_and_on_the_body() -> void:
	var parts := DragonMeshBuilder.build_parts(rig, def, {}, true)
	var verts: PackedVector3Array = parts["arrays"][Mesh.ARRAY_VERTEX]
	var box := AABB(verts[parts["plain_vertices"]], Vector3.ZERO)
	var mirrored := 0
	var points := {}
	for i in range(parts["plain_vertices"], verts.size()):
		box = box.expand(verts[i])
		points[verts[i].snappedf(0.001)] = true
	for p: Vector3 in points:
		if points.has((p * Vector3(-1.0, 1.0, 1.0)).snappedf(0.001)):
			mirrored += 1
	assert_almost_eq(box.get_center().x, 0.0, 0.001, "symmetric")
	assert_gt(mirrored, points.size() * 0.97, "every corner has its mirror image")
	assert_lt(box.size.x, def.body_radius * 2.6, "no wider than the body")
	assert_gt(box.position.y, 0.0, "above the ground")


func test_far_level_drops_the_scales() -> void:
	var mesh := DragonMeshBuilder.build(rig, def, {}, true)
	var surface := RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
	assert_eq((surface["lods"] as Array).size(), 2, "a middle and a far level")
	var parts := DragonMeshBuilder.build_parts(rig, def, {}, true)
	var total: int = (parts["arrays"][Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var plain: int = parts["plain_vertices"]
	var mid: int = parts["mid_vertices"]
	# 16-bit indices: two bytes each.
	assert_eq(int(surface["index_data"].size() / 2), plain + total - mid, "near: the skin and the small scales")
	assert_eq(int(surface["lods"][0]["index_data"].size() / 2), mid, "middle: the skin and the bigger scales")
	assert_eq(int(surface["lods"][1]["index_data"].size() / 2), plain, "far: only the skin")
	assert_between(DragonMeshBuilder.mid_lod_key(def), 0.0, DragonMeshBuilder.scale_lod_key(def), "the middle level comes first")
	var young := GrowthRules.grown_def(def, GrowthRules.by_id(&"hatchling"))
	assert_lt(DragonMeshBuilder.scale_lod_key(young), DragonMeshBuilder.scale_lod_key(def), "a young dragon drops them nearer")
	var bare_mesh := DragonMeshBuilder.build(rig, def, {}, false)
	assert_eq((RenderingServer.mesh_get_surface(bare_mesh.get_rid(), 0).get("lods", []) as Array).size(), 0, "no far level without scales")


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

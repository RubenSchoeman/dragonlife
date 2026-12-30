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


func test_every_flora_has_a_mesh_kind() -> void:
	for def: FloraDef in ContentRegistry.all("flora"):
		assert_true(FloraMeshes.KINDS.has(def.kind), "%s: kind %s is known" % [def.id, def.kind])


func test_trees_are_light_and_as_tall_as_dragons_can_climb() -> void:
	for def: FloraDef in ContentRegistry.all("flora"):
		if not def.climbable:
			continue
		var mesh := FloraMeshes.build(def)
		var tris := (mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		# Thousands stand in view at once.
		assert_lt(tris, 240, "%s: %d triangles" % [def.id, tris])
		assert_lt(def.trunk_height, mesh.get_aabb().end.y + 0.5, "%s: the climb ends in the tree" % def.id)
		assert_lte(def.scale_max, FloraFinder.MAX_TREE_SCALE, "%s: not over the biggest scale" % def.id)


func test_every_biome_has_several_kinds_of_tree() -> void:
	for biome: BiomeDef in ContentRegistry.all("biomes"):
		var trees := 0
		for id: StringName in biome.flora:
			if (ContentRegistry.get_def("flora", id) as FloraDef).climbable:
				trees += 1
		assert_gte(trees, 2, "%s has %d kinds of tree" % [biome.id, trees])


func test_every_tree_burns_and_leaves_its_own_charred_wood() -> void:
	# Owner rule 2026-12-30: all trees can catch fire and have a charred version.
	var seen := {}
	for def: FloraDef in ContentRegistry.all("flora"):
		if not def.climbable:
			assert_null(FloraMeshes.build_charred(def), "%s leaves nothing standing" % def.id)
			continue
		assert_gte(def.flammability, 0.2, "%s catches fire in a few breaths" % def.id)
		assert_gt(def.burn_seconds, 0.0, "%s burns" % def.id)
		var mesh := FloraMeshes.build_charred(def)
		var v: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		assert_lt(v.size() / 3, 160, "%s: light" % def.id)
		var live := FloraMeshes.build(def).get_aabb()
		assert_between(mesh.get_aabb().end.y, live.end.y * 0.4, live.end.y, "%s: burnt lower than it stood" % def.id)
		if not seen.has(def.kind):
			for kind: StringName in seen:
				var same: bool = v == seen[kind]
				var alike := def.kind in [&"broadleaf", &"vine_tree", &"willow"] and kind in [&"broadleaf", &"vine_tree", &"willow"]
				assert_eq(same, alike, "%s and %s char differently" % [def.kind, kind])
			seen[def.kind] = v

extends GutTest
## FloraLeaves: every kind of tree gets leaves, fewer the further off, on the
## same trunk and in about the same outline.


func _trees() -> Array[FloraDef]:
	var out: Array[FloraDef] = []
	for def: FloraDef in ContentRegistry.all("flora"):
		if FloraLeaves.has_leaves(def):
			out.append(def)
	return out


func _bounds(v: PackedVector3Array) -> AABB:
	var box := AABB(v[0], Vector3.ZERO)
	for p in v:
		box = box.expand(p)
	return box


func test_every_tree_has_every_level() -> void:
	assert_gt(_trees().size(), 15)
	for def in _trees():
		var before := 1 << 30
		var bare := _bounds(FloraMeshes.arrays(def)[Mesh.ARRAY_VERTEX])
		for level in FloraLeaves.LEVELS:
			var out := FloraLeaves.arrays(def, level)
			var v: PackedVector3Array = out[Mesh.ARRAY_VERTEX]
			var tris := v.size() / 3
			if level < FloraLeaves.SIMPLE:
				assert_lt(tris, before, "%s: level %d is lighter than the one before" % [def.id, level])
			before = tris
			assert_eq((out[Mesh.ARRAY_NORMAL] as PackedVector3Array).size(), v.size())
			assert_eq((out[Mesh.ARRAY_COLOR] as PackedColorArray).size(), v.size())
			var box := _bounds(v)
			assert_between(box.end.y, bare.end.y - 0.5, bare.end.y + 1.6, "%s: level %d as tall as the tree" % [def.id, level])
			for n: Vector3 in out[Mesh.ARRAY_NORMAL]:
				if not n.is_normalized():
					fail_test("%s: level %d has a bad normal %s" % [def.id, level, n])
					break
		assert_lt(FloraLeaves.arrays(def, FloraLeaves.SPARSE)[Mesh.ARRAY_VERTEX].size() / 3, 175, "%s: light far off" % def.id)
		assert_lt(before, 240, "%s: the bare shape stays light" % def.id)


func test_the_same_tree_every_time() -> void:
	var def: FloraDef = ContentRegistry.get_def("flora", &"oak")
	assert_eq(FloraLeaves.arrays(def, FloraLeaves.FULL), FloraLeaves.arrays(def, FloraLeaves.FULL))


func test_leaves_are_smaller_up_close() -> void:
	var def: FloraDef = ContentRegistry.get_def("flora", &"oak")
	var size := []
	for level in FloraLeaves.SIMPLE:
		var v: PackedVector3Array = FloraLeaves.arrays(def, level)[Mesh.ARRAY_VERTEX]
		var total := 0.0
		for i in range(v.size() - 300, v.size(), 3):
			total += ((v[i] + v[i + 1]) * 0.5).distance_to(v[i + 2])
		size.append(total)
	assert_lt(size[0], size[1])
	assert_lt(size[1], size[2])


func test_trunks_do_not_change() -> void:
	# What a dragon clings to: the wood of every level is the bare tree's.
	var def: FloraDef = ContentRegistry.get_def("flora", &"redwood")
	var wood := []
	for level in FloraLeaves.LEVELS:
		var out := FloraLeaves.arrays(def, level)
		var v := PackedVector3Array()
		for i in (out[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
			if (out[Mesh.ARRAY_TEX_UV] as PackedVector2Array)[i].x == 0.0:
				v.append((out[Mesh.ARRAY_VERTEX] as PackedVector3Array)[i])
		wood.append(v)
	assert_gt((wood[0] as PackedVector3Array).size(), 0)
	for level in FloraLeaves.LEVELS:
		assert_eq(wood[level], wood[0])


func test_bare_kinds_get_none() -> void:
	for id: StringName in [&"cactus", &"dead_tree", &"charred_pine", &"boulder", &"bush"]:
		assert_false(FloraLeaves.has_leaves(ContentRegistry.get_def("flora", id)), "%s has no leaves" % id)


func test_level_at() -> void:
	assert_eq(FloraLeaves.level_at(0.0, 500.0), FloraLeaves.CLOSE)
	assert_eq(FloraLeaves.level_at(100.0, 500.0), FloraLeaves.FULL)
	assert_eq(FloraLeaves.level_at(300.0, 500.0), FloraLeaves.THIN)
	assert_eq(FloraLeaves.level_at(800.0, 3072.0), FloraLeaves.SPARSE)
	assert_eq(FloraLeaves.level_at(500.0, 500.0), FloraLeaves.SIMPLE)
	assert_eq(FloraLeaves.level_at(0.0, 0.0), FloraLeaves.SIMPLE, "no leaves at all")

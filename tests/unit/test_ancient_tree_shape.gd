extends GutTest
## AncientTreeShape and TreeGrower: the grown body of each kind of ancient
## tree: solid trunk, an open crown floor to land and nest on, limbs that
## reach far out, the same every time, and a voxel grid holding exactly the
## server's values. See docs/design/ancient_trees.md, "Phase 30b".


func _defs() -> Array:
	return ContentRegistry.all("ancient_trees")


func _oak() -> AncientTreeDef:
	return ContentRegistry.get_def("ancient_trees", &"elder_oak")


func test_every_biome_kind_exists() -> void:
	assert_eq(_defs().size(), 7, "one kind for each of the seven biomes")


func test_the_same_kind_grows_the_same_tree() -> void:
	var a := TreeGrower.grow(_oak())
	var b := TreeGrower.grow(_oak())
	assert_eq(str(a), str(b), "same def, same skeleton")
	var c := _oak().duplicate() as AncientTreeDef
	c.seed += 1
	assert_ne(str(TreeGrower.grow(c)), str(a), "another seed turns the branches")


func test_the_trunk_is_solid_and_the_air_round_it_is_not() -> void:
	for def: AncientTreeDef in _defs():
		var s := AncientTreeShape.new(def)
		for y in [10.0, 60.0, def.crown_height - 15.0]:
			assert_lt(s.sdf(Vector3(0, y, 0)), -2.0, "%s: inside the trunk at %.0f m" % [def.id, y])
		assert_gt(s.sdf(Vector3(0, -60.0, 0)), 20.0, "%s: nothing deep under the foot" % def.id)


func test_the_crown_floor_is_solid_with_room_over_it() -> void:
	for def: AncientTreeDef in _defs():
		var s := AncientTreeShape.new(def)
		var floor_y := s.crown_floor()
		assert_between(floor_y, def.crown_height - 1.0, def.crown_height + 8.0, "%s: floor near the crown height (%.1f)" % [def.id, floor_y])
		for side in [Vector2(1, 0), Vector2(0, 1), Vector2(-1, -0.3)]:
			var spot := s.floor_point(side)
			assert_almost_eq(spot.y, floor_y, 0.01)
			assert_lt(s.sdf(spot - Vector3(0, 1.0, 0)), 0.0, "%s: solid just under the floor toward %s" % [def.id, side])
			for up in [2.0, 4.0, 8.0]:
				assert_gt(s.sdf(spot + Vector3(0, up, 0)), 0.0, "%s: open air %.0f m over the floor toward %s" % [def.id, up, side])
		assert_true(s.in_crown(s.floor_point() + Vector3.UP * 2.0), "%s: over the floor is in the crown" % def.id)
		assert_false(s.in_crown(Vector3(def.trunk_radius + 3.0, 2.0, 0)), "%s: the foot is not" % def.id)


func test_every_crown_floor_is_flat_enough_for_a_nest() -> void:
	# Owner request 2026-12-30: a giant fir's domed floor round its leader
	# was too uneven for any nest. Every kind's floor is now a flat disc.
	var flat_max: float = (ContentRegistry.get_def("nests", &"ice") as NestDef).flatness_max
	for def: AncientTreeDef in _defs():
		var s := AncientTreeShape.new(def)
		var sdf := func(p: Vector3) -> float: return s.sdf(p)
		for side in [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0.3, -1)]:
			var spot := s.floor_point(side)
			var f := NestSurvey.flatness_at(sdf, spot)
			assert_lt(f, flat_max * NestRules.FLAT_SHARE, "%s: flat where you come out on the crown toward %s (%.2f m)" % [def.id, side, f])
		# Room for several nests: flat spots on a 2 m grid over the floor.
		var room := 0
		var r := int(def.floor_radius)
		for x in range(-r, r + 1, 2):
			for z in range(-r, r + 1, 2):
				var y := NestSurvey.floor_or_nan(sdf, Vector3(x, s.crown_floor() + 1.0, z))
				if not is_nan(y) and absf(y - s.crown_floor()) < 0.5 and NestSurvey.flatness_at(sdf, Vector3(x, y, z)) <= flat_max:
					room += 1
		assert_gt(room, 40, "%s: room on the crown floor (%d flat spots 2 m apart)" % [def.id, room])


func test_limbs_reach_out_to_the_sides_and_over_the_crown() -> void:
	for def: AncientTreeDef in _defs():
		var s := AncientTreeShape.new(def)
		assert_gt(s.reach, def.trunk_radius * 2.5, "%s: reaches well past its trunk (%.0f m)" % [def.id, s.reach])
		assert_gt(s.bounds.end.y, s.crown_floor() + 20.0, "%s: limbs over the crown" % def.id)
		assert_gt(s.ground_reach, def.trunk_radius, "%s: roots past the trunk" % def.id)


func test_far_from_the_tree_the_distance_is_to_its_bounds() -> void:
	var s := AncientTreeShape.new(_oak())
	var p := Vector3(s.bounds.end.x + 100.0, 50.0, 0.0)
	assert_almost_eq(s.sdf(p), p.x - s.bounds.end.x, 0.01)
	assert_eq(s.sdf(Vector3(s.bounds.end.x - 0.5, s.bounds.end.y - 0.5, s.bounds.end.z - 0.5)), AncientTreeShape.FAR, "nothing near: the far value")


func test_the_grid_holds_the_servers_values() -> void:
	var s := AncientTreeShape.new(_oak())
	var cell := 3.0
	var grid := s.fill_grid(cell)
	var res: Vector3i = grid.res
	var values: PackedFloat32Array = grid.sdf_f32
	assert_eq(values.size(), res.x * res.y * res.z)
	assert_almost_eq((grid.max_pos as Vector3).x - (grid.min_pos as Vector3).x, res.x * cell, 0.001, "max_pos one cell past the last sample")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var worst := 0.0
	var inside := 0
	for n in 400:
		var i := Vector3i(rng.randi() % res.x, rng.randi() % res.y, rng.randi() % res.z)
		var want := s.sdf((grid.min_pos as Vector3) + Vector3(i) * cell)
		worst = maxf(worst, absf(values[i.y + res.y * (i.x + res.x * i.z)] - want))
		if want < 0.0:
			inside += 1
	assert_lt(worst, 0.001, "every sample is the shape's value there (y fastest, then x, then z)")
	assert_gt(inside, 0, "some samples are in the wood")
	# Between samples the grid is close to the shape near the surface.
	var off := 0.0
	var m := 0
	for n in 400:
		var part: Array = s.parts[rng.randi() % s.parts.size()]
		if part[0] != AncientTreeShape.Kind.CAPSULE:
			continue
		var p: Vector3 = (part[1] as Vector3).lerp(part[2], rng.randf()) + Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized() * part[3]
		var g := AncientTreeShape.sample_grid(grid, p)
		if is_inf(g):
			continue
		off += absf(g - s.sdf(p))
		m += 1
	assert_lt(off / maxf(m, 1), cell * 0.5, "near the bark the grid follows the shape (mean %.2f m at %.0f m cells)" % [off / maxf(m, 1), cell])


func test_trunk_radius_tapers_to_the_fork() -> void:
	var def := _oak()
	var s := AncientTreeShape.new(def)
	assert_almost_eq(s.trunk_radius_at(0.0), TreeGrower.trunk_radius(def, 0.0), 0.01)
	assert_gt(s.trunk_radius_at(0.0), s.trunk_radius_at(def.crown_height - 10.0), "thinner up high")
	assert_almost_eq(s.trunk_radius_at(TreeGrower.fork_y(def)), def.fork_radius, 0.01)
	assert_eq(s.trunk_radius_at(s.crown_floor() + 1.0), 0.0)
	assert_lt(s.sdf(Vector3(s.trunk_radius_at(40.0) - 1.0, 40.0, 0.0)), 0.5, "the bark is about there")


func test_a_fir_has_a_leader_over_its_crown() -> void:
	var def: AncientTreeDef = ContentRegistry.get_def("ancient_trees", &"giant_fir")
	var s := AncientTreeShape.new(def)
	assert_lt(s.sdf(Vector3(0, s.crown_floor() + 30.0, 0)), 0.0, "the leader goes on up")
	assert_gt(s.bounds.end.y, def.leader_height - 5.0)

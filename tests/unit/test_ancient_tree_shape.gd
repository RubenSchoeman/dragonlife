extends GutTest
## AncientTreeShape: the body of each kind of ancient tree, worked out from
## its def: solid trunk, open crown floor to land and nest on, branches that
## reach far out. See docs/design/ancient_trees.md.


func _defs() -> Array:
	return ContentRegistry.all("ancient_trees")


func test_every_biome_kind_exists() -> void:
	assert_eq(_defs().size(), 7, "one kind for each of the seven biomes")


func test_the_trunk_is_solid_and_the_air_round_it_is_not() -> void:
	for def: AncientTreeDef in _defs():
		var s := AncientTreeShape.new(def)
		for y in [10.0, 60.0, def.crown_height - 10.0]:
			assert_lt(s.sdf(Vector3(0, y, 0)), -2.0, "%s: inside the trunk at %.0f m" % [def.id, y])
		assert_gt(s.sdf(Vector3(0, -60.0, 0)), 20.0, "%s: nothing deep under the foot" % def.id)


func test_the_crown_floor_is_solid_with_room_over_it() -> void:
	for def: AncientTreeDef in _defs():
		var s := AncientTreeShape.new(def)
		var floor_y := s.crown_floor()
		assert_lt(s.sdf(Vector3(2, floor_y - 1.0, 1)), 0.0, "%s: solid just under the crown floor" % def.id)
		for r in [0.0, 4.0, def.platform_radius * 0.5]:
			for y in [1.0, 4.0, 8.0]:
				var p := Vector3(r, floor_y + y, 0).rotated(Vector3.UP, 0.9)
				assert_gt(s.sdf(p), 0.0, "%s: open air %.0f m over the floor, %.0f m out" % [def.id, y, r])
		assert_true(s.in_crown(Vector3(3, floor_y + 2.0, 0)), "%s: over the floor is in the crown" % def.id)
		assert_false(s.in_crown(Vector3(3, 2.0, 0)), "%s: the foot is not" % def.id)


func test_branches_reach_out_to_the_sides() -> void:
	for def: AncientTreeDef in _defs():
		var s := AncientTreeShape.new(def)
		assert_gt(s.reach, def.trunk_radius * 2.5, "%s: reaches well past its trunk" % def.id)
		assert_gt(s.bounds.end.y, s.crown_floor() + 20.0, "%s: leaves over the crown" % def.id)


func test_far_from_the_tree_the_distance_is_to_its_bounds() -> void:
	var s := AncientTreeShape.new(ContentRegistry.get_def("ancient_trees", &"elder_oak"))
	var p := Vector3(s.reach + 100.0, 50.0, 0.0)
	assert_almost_eq(s.sdf(p), p.x - s.bounds.end.x, 0.01)
	# Just inside the cut-off the parts give a positive distance too.
	var q := Vector3(s.bounds.end.x + AncientTreeShape.FAR - 0.5, 50.0, 0.0)
	assert_gt(s.sdf(q), 0.0)


func test_trunk_radius_tapers_to_the_crown() -> void:
	var def: AncientTreeDef = ContentRegistry.get_def("ancient_trees", &"elder_oak")
	var s := AncientTreeShape.new(def)
	assert_almost_eq(s.trunk_radius_at(0.0), def.trunk_radius, 0.01)
	assert_almost_eq(s.trunk_radius_at(def.crown_height), def.crown_trunk_radius, 0.01)
	assert_eq(s.trunk_radius_at(def.crown_height + 1.0), 0.0)

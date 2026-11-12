extends GutTest

var def := DragonDef.new()
var rig := DragonRig.new(def)


func test_every_bone_has_a_known_parent_listed_before_it() -> void:
	assert_eq(rig.index(&"root"), 0)
	assert_eq(rig.parents[0], -1)
	for i in range(1, rig.bone_count()):
		assert_between(rig.parents[i], 0, i - 1, "parent of %s" % rig.names[i])


func test_bone_names_are_unique() -> void:
	var seen := {}
	for bone in rig.names:
		assert_false(seen.has(bone), "duplicate bone %s" % bone)
		seen[bone] = true
	assert_eq(rig.index(&"no_such_bone"), -1)


func test_left_and_right_sides_mirror_each_other() -> void:
	for pair: Array in [[&"wing_l_hand", &"wing_r_hand"], [&"leg_fl_foot", &"leg_fr_foot"], [&"leg_hl_lower", &"leg_hr_lower"]]:
		var l := rig.position_of(pair[0])
		var r := rig.position_of(pair[1])
		assert_almost_eq(l, Vector3(-r.x, r.y, r.z), Vector3.ONE * 0.0001)
		assert_lt(l.x, 0.0, "left is -X")


func test_head_is_in_front_and_tail_behind() -> void:
	assert_lt(rig.position_of(&"head").z, rig.position_of(&"chest").z, "forward is -Z")
	assert_gt(rig.points[&"tail_tip"].z, rig.position_of(&"hips").z)
	assert_gt(rig.position_of(&"head").y, rig.position_of(&"chest").y, "head held high")


func test_local_positions_add_up_to_model_positions() -> void:
	var i := rig.index(&"wing_l_hand")
	var sum := Vector3.ZERO
	while i >= 0:
		sum += rig.local_position(i)
		i = rig.parents[i]
	assert_almost_eq(sum, rig.position_of(&"wing_l_hand"), Vector3.ONE * 0.0001)


func test_size_follows_the_def() -> void:
	var big := DragonDef.new()
	big.wing_length = def.wing_length * 2.0
	var big_rig := DragonRig.new(big)
	assert_gt(absf(big_rig.points[&"wing_l_tip"].x), absf(rig.points[&"wing_l_tip"].x) * 1.8)

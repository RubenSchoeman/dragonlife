extends GutTest
## WeaponRules and WeaponDef content (docs/design/human_player.md, Part C).


func test_content_weapons_are_valid() -> void:
	var ids := ContentRegistry.ids("weapons")
	for want in [&"sword", &"spear", &"bow", &"crossbow"]:
		assert_true(ids.has(want), "%s exists" % want)
	for w: WeaponDef in ContentRegistry.all("weapons"):
		assert_eq(w.problems().size(), 0, "%s: %s" % [w.id, w.problems()])
		if w.is_ranged():
			assert_not_null(w.missile_def(), "%s shoots a known missile" % w.id)
			assert_eq(w.missile_def().shooter, &"human")
	assert_true(WeaponDef.by_id(&"sword").can_block())
	assert_false(WeaponDef.by_id(&"bow").can_block())
	assert_gt(WeaponDef.by_id(&"spear").reach, WeaponDef.by_id(&"sword").reach, "the spear reaches farther")


func test_problems() -> void:
	var w := WeaponDef.new()
	w.id = &"bad"
	w.held = &"lance"
	w.missile = &"arrow"
	w.block_share = 0.5
	assert_gt(w.problems().size(), 1)


func test_melee_reach_and_arc() -> void:
	var sword := WeaponDef.by_id(&"sword")
	var chest := Vector3(0.0, 1.2, 0.0)
	# Facing −Z (yaw 0).
	assert_true(WeaponRules.melee_hits(sword, chest, 0.0, Vector3(0.0, 1.0, -1.8), 0.4), "in front, in reach")
	assert_false(WeaponRules.melee_hits(sword, chest, 0.0, Vector3(0.0, 1.0, -3.0), 0.4), "too far")
	assert_false(WeaponRules.melee_hits(sword, chest, 0.0, Vector3(0.0, 1.0, 1.5), 0.4), "behind")
	assert_true(WeaponRules.melee_hits(sword, chest, PI, Vector3(0.0, 1.0, 1.5), 0.4), "turned round")
	var spear := WeaponDef.by_id(&"spear")
	assert_true(WeaponRules.melee_hits(spear, chest, 0.0, Vector3(0.0, 1.0, -2.8), 0.4), "the spear reaches past 2.8 m")
	assert_false(WeaponRules.melee_hits(spear, chest, 0.0, Vector3(1.5, 1.0, -1.5), 0.2), "but only straight ahead")
	assert_true(WeaponRules.melee_hits(sword, chest, 0.0, Vector3(1.0, 1.0, -1.0), 0.2), "the sword sweeps wider")


func test_block_factor() -> void:
	var sword := WeaponDef.by_id(&"sword")
	var fwd := Vector3(0.0, 0.0, -1.0)
	assert_almost_eq(WeaponRules.block_factor(sword, true, fwd, Vector3(0.0, 0.0, -2.0)), 1.0 - sword.block_share, 0.001)
	assert_eq(WeaponRules.block_factor(sword, false, fwd, Vector3(0.0, 0.0, -2.0)), 1.0, "not blocking")
	assert_eq(WeaponRules.block_factor(sword, true, fwd, Vector3(0.0, 0.0, 2.0)), 1.0, "from behind")
	assert_eq(WeaponRules.block_factor(sword, true, fwd, Vector3.INF), 1.0, "from nowhere")
	assert_eq(WeaponRules.block_factor(WeaponDef.by_id(&"bow"), true, fwd, Vector3(0.0, 0.0, -2.0)), 1.0)


func test_shot_velocity() -> void:
	var bow := WeaponDef.by_id(&"bow")
	var v := WeaponRules.shot_velocity(bow, 0.0, 0.0, 1.0)
	assert_almost_eq(v.length(), bow.missile_speed, 0.01)
	assert_almost_eq(v.normalized().z, -1.0, 0.001, "along the look")
	var up := WeaponRules.shot_velocity(bow, PI * 0.5, 0.3, 0.0)
	assert_almost_eq(up.length(), bow.missile_speed * 0.5, 0.01, "a weak draw flies slower")
	assert_lt(up.x, 0.0, "yaw 90° looks along −X")
	assert_gt(up.y, 0.0, "pitch up aims up")

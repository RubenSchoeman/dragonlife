extends GutTest

var def := DragonDef.new()


func test_chest_is_in_front_and_above() -> void:
	var c := DigRules.chest(def, Vector3.ZERO, 0.0)
	assert_lt(c.z, 0.0, "yaw 0 faces -Z")
	assert_gt(c.y, def.leg_length)


func test_reach() -> void:
	assert_true(DigRules.in_reach(def, Vector3.ZERO, Vector3(def.dig_reach - 0.1, 0, 0)))
	assert_false(DigRules.in_reach(def, Vector3.ZERO, Vector3(def.dig_reach + 1.0, 0, 0)))
	assert_true(DigRules.in_reach(def, Vector3.ZERO, Vector3(def.dig_reach + 1.0, 0, 0), DigRules.REACH_SLACK))


func test_interval_follows_power() -> void:
	var normal := DigRules.interval_ticks(def, 1.0, 60)
	assert_eq(normal, roundi(60.0 / def.dig_rate))
	assert_eq(DigRules.interval_ticks(def, 2.0, 60), normal / 2, "twice the power, twice as many bites")
	assert_gte(DigRules.interval_ticks(def, 1000.0, 60), 1)


func test_rate_allows_one_bite_of_credit_only() -> void:
	var interval := 30
	var ready := 0
	var now := 1000
	# Steady bites are fine.
	for i in 5:
		assert_true(DigRules.rate_ok(now, ready, interval))
		ready = DigRules.next_ready_tick(now, ready, interval)
		now += interval
	# Two bunched together (late packet) are fine, a third is not.
	assert_true(DigRules.rate_ok(now, ready, interval))
	ready = DigRules.next_ready_tick(now, ready, interval)
	assert_true(DigRules.rate_ok(now, ready, interval))
	ready = DigRules.next_ready_tick(now, ready, interval)
	assert_false(DigRules.rate_ok(now, ready, interval))


func test_bite_goes_past_the_surface() -> void:
	var op := DigRules.bite(def, Vector3.ZERO, Vector3(0, 0, -4))
	assert_lt(op.center.z, -4.0)
	assert_almost_eq(op.radius, def.dig_radius, 0.0001)


func test_ground_and_floor() -> void:
	assert_true(DigRules.has_ground(-1.0, 1.8))
	assert_true(DigRules.has_ground(1.0, 1.8), "surface within one radius")
	assert_false(DigRules.has_ground(10.0, 1.8), "thin air")
	assert_false(DigRules.above_floor(DigOp.remove_sphere(Vector3(0, -299, 0), 2.0)))
	assert_true(DigRules.above_floor(DigOp.remove_sphere(Vector3(0, -50, 0), 2.0)))

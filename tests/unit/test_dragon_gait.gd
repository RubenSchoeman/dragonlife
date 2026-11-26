extends GutTest
## DragonGait: a cat's walk and gallop.


func _order(run: float) -> Array[StringName]:
	var out: Array[StringName] = []
	var steps := 200
	for i in steps:
		var from := float(i) / steps
		var to := fmod(float(i + 1) / steps, 1.0)
		out.append_array(DragonGait.footfalls(from, to, run))
	return out


## The order starting from the hind left foot.
func _from_hl(order: Array[StringName]) -> Array[StringName]:
	var i := order.find(&"hl")
	var out: Array[StringName] = []
	for k in order.size():
		out.append(order[(i + k) % order.size()])
	return out


func test_walk_is_a_cats_lateral_walk() -> void:
	assert_eq(_from_hl(_order(0.0)), [&"hl", &"fl", &"hr", &"fr"] as Array[StringName])


func test_gallop_is_rotary() -> void:
	assert_eq(_from_hl(_order(1.0)), [&"hl", &"hr", &"fr", &"fl"] as Array[StringName])


func test_every_foot_lands_once_a_stride_at_any_blend() -> void:
	for run: float in [0.0, 0.3, 0.7, 1.0]:
		var order := _order(run)
		assert_eq(order.size(), 4, "four footfalls a stride at run %.1f" % run)
		for leg: StringName in DragonGait.LEGS:
			assert_true(order.has(leg), "%s lands at run %.1f" % [leg, run])


func test_walking_keeps_two_feet_down_and_galloping_less() -> void:
	var fewest_walk := 4
	var total_walk := 0
	var total_run := 0
	for i in 100:
		var p := i / 100.0
		fewest_walk = mini(fewest_walk, DragonGait.feet_down(p, 0.0))
		total_walk += DragonGait.feet_down(p, 0.0)
		total_run += DragonGait.feet_down(p, 1.0)
	assert_gte(fewest_walk, 2, "a walking dragon always has two feet down")
	assert_lt(total_run, total_walk, "a gallop spends longer in the air")
	assert_lt(DragonGait.duty(1.0), DragonGait.duty(0.0))


func test_run_amount_from_walk_to_run_speed() -> void:
	assert_eq(DragonGait.run_amount(3.0, 5.0, 11.0), 0.0)
	assert_eq(DragonGait.run_amount(5.0, 5.0, 11.0), 0.0)
	assert_almost_eq(DragonGait.run_amount(8.0, 5.0, 11.0), 0.5, 0.01)
	assert_eq(DragonGait.run_amount(12.0, 5.0, 11.0), 1.0)


func test_strides_quicken_with_speed_and_are_quicker_for_short_legs() -> void:
	assert_eq(DragonGait.stride_rate(0.0, 1.5), 0.0)
	assert_gt(DragonGait.stride_rate(4.0, 1.5), DragonGait.stride_rate(2.0, 1.5))
	assert_gt(DragonGait.stride_rate(3.0, 0.5), DragonGait.stride_rate(3.0, 1.5), "a hatchling's short legs step faster")
	assert_gt(DragonGait.stride_length(11.0, 1.5, 1.0), 2.0 * DragonGait.stride_length(5.0, 1.5, 0.0), "a gallop's strides are long")


func test_a_walking_stance_fits_under_the_leg() -> void:
	# The ground a planted foot covers walking is no more than about one leg
	# length, so it need not slide.
	for speed: float in [1.0, 3.0, 5.0]:
		var stance := DragonGait.duty(0.0) * DragonGait.stride_length(speed, 1.5, 0.0)
		assert_lt(stance, 1.5 * 1.25, "stance at %.0f m/s" % speed)

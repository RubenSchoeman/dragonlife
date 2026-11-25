extends GutTest
## FallRules: the arc something let go of falls along, and where it lands.


func _flat(_x: float, _z: float, _y: float) -> float:
	return 10.0


func test_dropped_from_rest_falls_straight_down_and_lands_on_the_ground() -> void:
	var from := Vector3(5.0, 32.0, -3.0)
	var land := FallRules.landing(from, Vector3.ZERO, _flat)
	var t := sqrt(2.0 * 22.0 / FallRules.GRAVITY)
	assert_almost_eq(float(land["time"]), t, 0.01, "falls 22 m in the time gravity takes")
	assert_almost_eq((land["to"] as Vector3).distance_to(Vector3(5.0, 10.0, -3.0)), 0.0, 0.001, "lands right below")
	assert_almost_eq(float(land["speed"]), FallRules.GRAVITY * t, 0.2, "hits at the speed it fell to")
	assert_almost_eq(float(land["height"]), 22.0, 0.001)


func test_it_keeps_the_carriers_speed_and_lands_ahead() -> void:
	var from := Vector3(0.0, 30.0, 0.0)
	var vel := FallRules.start_velocity(Vector3(20.0, 0.0, 0.0))
	var land := FallRules.landing(from, vel, _flat)
	var to: Vector3 = land["to"]
	assert_almost_eq(to.x, 20.0 * float(land["time"]), 0.01, "carried on as far as its speed takes it")
	assert_almost_eq(FallRules.at(from, vel, float(land["time"])).y, 10.0, 0.01, "the arc meets the ground where it lands")


func test_thrown_up_it_rises_first_and_counts_the_whole_drop() -> void:
	var from := Vector3(0.0, 12.0, 0.0)
	var land := FallRules.landing(from, Vector3(0.0, 11.0, 0.0), _flat)
	var rise := 11.0 * 11.0 / (2.0 * FallRules.GRAVITY)
	assert_almost_eq(float(land["height"]), 2.0 + rise, 0.05, "fell from the top of the arc")


func test_a_dive_does_not_fling_it_far_and_falling_has_a_top_speed() -> void:
	var vel := FallRules.start_velocity(Vector3(80.0, -100.0, 0.0))
	assert_almost_eq(Vector2(vel.x, vel.z).length(), FallRules.MAX_THROW, 0.001)
	assert_almost_eq(vel.y, -FallRules.MAX_FALL_SPEED, 0.001)
	var land := FallRules.landing(Vector3(0.0, 600.0, 0.0), Vector3.ZERO, _flat)
	assert_almost_eq(float(land["speed"]), FallRules.MAX_FALL_SPEED, 0.001, "no faster than the top speed")
	assert_lt(float(land["time"]), FallRules.MAX_TIME)


func test_already_on_the_ground_it_lands_at_once() -> void:
	var land := FallRules.landing(Vector3(0.0, 10.0, 0.0), Vector3(3.0, 0.0, 0.0), _flat)
	assert_eq(float(land["time"]), 0.0)
	assert_eq(float(land["speed"]), 0.0)


func test_it_lands_on_a_ledge_it_reaches_before_the_ground() -> void:
	# A step 20 m up beyond x = 4: thrown sideways, it lands on the step.
	var ledge := func(x: float, _z: float, _y: float) -> float: return 20.0 if x > 4.0 else 0.0
	var land := FallRules.landing(Vector3(0.0, 30.0, 0.0), Vector3(10.0, 0.0, 0.0), ledge)
	var to: Vector3 = land["to"]
	assert_almost_eq(to.y, 20.0, 0.001, "on the step")
	assert_gt(to.x, 4.0)


func test_an_item_falls_on_a_client_from_its_record() -> void:
	var item := FoodItem.new(7, ContentRegistry.get_def("foods", &"meat") as FoodDef, Vector3.ZERO)
	var from := Vector3(0.0, 30.0, 0.0)
	item.start_fall(from, Vector3(4.0, 0.0, 0.0), FallRules.landing(from, Vector3(4.0, 0.0, 0.0), _flat))
	assert_true(item.falling())
	item.fall_t = 0.5
	var copy := FoodItem.from_record(item.to_record())
	assert_true(copy.falling(), "the record carries the fall")
	assert_almost_eq(copy.drawn_position(copy.fall_seen_ms).distance_to(FallRules.at(from, Vector3(4.0, 0.0, 0.0), 0.5)), 0.0, 0.001,
			"drawn where the server has it")
	assert_eq(copy.drawn_position(copy.fall_seen_ms + 10000), item.fall_to, "after the fall it lies where it landed")
	var saved: Array = item.to_dict()["position"]
	assert_eq(Vector3(saved[0], saved[1], saved[2]), item.fall_to, "saved where it lands")

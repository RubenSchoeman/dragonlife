extends GutTest


func test_enters_within_range() -> void:
	var i := Interest.new()
	var change := i.update(Vector3.ZERO, {1: Vector3(100, 0, 0), 2: Vector3(Interest.ENTER_RANGE + 1.0, 0, 0)})
	assert_eq(change["enter"], [1] as Array[int])
	assert_eq(change["leave"], [] as Array[int])
	assert_true(i.sees(1))
	assert_false(i.sees(2))


func test_hysteresis_between_enter_and_leave_range() -> void:
	var i := Interest.new()
	i.update(Vector3.ZERO, {1: Vector3(100, 0, 0)})
	var between := (Interest.ENTER_RANGE + Interest.LEAVE_RANGE) * 0.5
	var change := i.update(Vector3.ZERO, {1: Vector3(between, 0, 0)})
	assert_true(change["leave"].is_empty(), "still known between the two ranges")
	assert_true(i.sees(1))
	change = i.update(Vector3.ZERO, {1: Vector3(Interest.LEAVE_RANGE + 1.0, 0, 0)})
	assert_eq(change["leave"], [1] as Array[int])
	change = i.update(Vector3.ZERO, {1: Vector3(between, 0, 0)})
	assert_true(change["enter"].is_empty(), "does not come back until inside the enter range")


func test_removed_entities_leave() -> void:
	var i := Interest.new()
	i.update(Vector3.ZERO, {1: Vector3.ZERO, 2: Vector3.ONE})
	var change := i.update(Vector3.ZERO, {2: Vector3.ONE})
	assert_eq(change["leave"], [1] as Array[int])
	i.forget(2)
	assert_false(i.sees(2))


func test_range_is_measured_in_3d() -> void:
	var i := Interest.new()
	i.update(Vector3.ZERO, {1: Vector3(0, Interest.ENTER_RANGE + 10.0, 0)})
	assert_false(i.sees(1))

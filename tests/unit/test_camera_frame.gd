extends GutTest
## CameraFrame (docs/design/gecko_climb.md): the view's up eases to the
## surface's, carries the look round with it, and settles back to world
## angles on the world's up.

const DT := 1.0 / 60.0


func _run(f: CameraFrame, target: Vector3, seconds: float, angles: Vector2) -> Vector2:
	var t := 0.0
	while t < seconds:
		angles = f.step(target, DT, angles)
		t += DT
	return angles


func test_level_by_default_and_angles_are_world_angles() -> void:
	var f := CameraFrame.new()
	assert_true(f.is_level())
	var a := f.step(Vector3.UP, DT, Vector2(0.5, -0.3))
	assert_eq(a, Vector2(0.5, -0.3))
	assert_almost_eq(f.world_dir(0.5, -0.3).distance_to(CameraFrame.dir(0.5, -0.3)), 0.0, 0.0001)


func test_rolls_onto_a_wall_and_upside_down_under_a_roof() -> void:
	var f := CameraFrame.new()
	var a := _run(f, Vector3(0, 0, 1), 0.2, Vector2.ZERO)
	var mid := f.up()
	assert_true(mid.z > 0.2 and mid.z < 0.9, "eases, not at once (%s)" % mid)
	_run(f, Vector3(0, 0, 1), 3.0, a)
	assert_almost_eq(f.up().distance_to(Vector3(0, 0, 1)), 0.0, 0.01, "on the wall")
	_run(f, Vector3.DOWN, 3.0, a)
	assert_almost_eq(f.up().distance_to(Vector3.DOWN), 0.0, 0.01, "upside down under the roof")


func test_the_look_turns_with_the_frame() -> void:
	# Behind a dragon walking north into a wall facing south (+z): the look
	# north and level comes round to look up the wall.
	var f := CameraFrame.new()
	var a := _run(f, Vector3(0, 0, 1), 3.0, Vector2.ZERO)
	var look := f.world_dir(a.x, a.y)
	assert_gt(look.y, 0.95, "looks up the wall (%s)" % look)


func test_settles_back_to_world_angles_keeping_the_look() -> void:
	var f := CameraFrame.new()
	var a := _run(f, Vector3(0.6, 0, 0.8), 3.0, Vector2(0.4, -0.2))
	var before := f.world_dir(a.x, a.y)
	var steps := 0
	while not f.is_level() and steps < 600:
		before = f.world_dir(a.x, a.y)
		a = f.step(Vector3.UP, DT, a)
		steps += 1
	assert_true(f.is_level(), "back to none")
	assert_lt(CameraFrame.dir(a.x, a.y).angle_to(before), 0.02, "the look did not jump on settling")


func test_straight_over_does_not_stall() -> void:
	var f := CameraFrame.new()
	_run(f, Vector3.DOWN, 4.0, Vector2.ZERO)
	assert_almost_eq(f.up().distance_to(Vector3.DOWN), 0.0, 0.01)


func test_angles_of_inverts_dir() -> void:
	for a: Vector2 in [Vector2(0, 0), Vector2(1.2, -0.4), Vector2(-2.5, 1.0)]:
		var back := CameraFrame.angles_of(CameraFrame.dir(a.x, a.y))
		assert_almost_eq(back.x, a.x, 0.0001)
		assert_almost_eq(back.y, a.y, 0.0001)

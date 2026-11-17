extends GutTest
## CircleFlight: the test autopilot that circles a castle (console
## `circle`, scenario `siege`). See docs/design/siege.md, "Balance (task 4)".


func test_on_the_circle_it_flies_along_it_at_its_speed() -> void:
	var f := CircleFlight.new(Vector3.ZERO, 100.0, 20.0, 25.0)
	var v := f.velocity_at(Vector3(100, 25, 0), 0.0)
	assert_almost_eq(Vector2(v.x, v.z).length(), 20.0, 0.01, "its speed")
	assert_almost_eq(v.x, 0.0, 0.01, "along the circle, not out of it")
	assert_almost_eq(v.y, 0.0, 0.01, "at its height")
	f.direction = -1.0
	assert_almost_eq(f.velocity_at(Vector3(100, 25, 0), 0.0).z, -v.z, 0.01, "the other way round")


func test_it_steers_back_onto_the_circle_and_its_height() -> void:
	var f := CircleFlight.new(Vector3.ZERO, 100.0, 20.0, 25.0)
	assert_lt(f.velocity_at(Vector3(140, 25, 0), 0.0).x, 0.0, "too far out: in")
	assert_gt(f.velocity_at(Vector3(60, 25, 0), 0.0).x, 0.0, "too far in: out")
	assert_lte(Vector2(f.velocity_at(Vector3(300, 25, 0), 0.0).x, f.velocity_at(Vector3(300, 25, 0), 0.0).z).length(), 20.01, "never faster than its speed")
	assert_gt(f.velocity_at(Vector3(100, 10, 0), 0.0).y, 0.0, "too low: climbs")
	assert_eq(f.velocity_at(Vector3(100, -200, 0), 0.0).y, CircleFlight.MAX_CLIMB, "at most so fast")
	assert_gt(f.velocity_at(Vector3(100, 30, 0), 20.0).y, 0.0, "keeps over the ground")
	f.floor_y = 40.0
	assert_gt(f.velocity_at(Vector3(100, 50, 0), 0.0).y, 0.0, "and over a castle's plinth")


func test_yaw_points_along_the_velocity() -> void:
	var yaw := CircleFlight.yaw_of(Vector3(10, 0, 0), 0.0)
	assert_almost_eq(-sin(yaw), 1.0, 0.001)
	assert_almost_eq(-cos(yaw), 0.0, 0.001)
	assert_eq(CircleFlight.yaw_of(Vector3.ZERO, 1.5), 1.5, "standing still: keeps it")

extends GutTest

var def := DragonDef.new()


func test_fastest_speed_covers_every_movement_limit() -> void:
	var fastest := MoveCheck.fastest_speed(def)
	assert_gt(fastest, def.dive_speed)
	assert_gt(fastest, Vector2(def.dive_speed, def.dive_sink).length(), "a dive moves forward and down at once")


func test_normal_moves_pass() -> void:
	var check := MoveCheck.new(def)
	var dt := 1.0 / 60.0
	var dive := Vector3(def.dive_speed, -def.dive_sink, 0.0) * dt
	assert_true(check.move_ok(Vector3.ZERO, dive, dt))
	assert_true(check.move_ok(Vector3.ZERO, Vector3(2.0, 0, 0), 0.0), "the slack allows a small step even with no time")


func test_teleporting_fails() -> void:
	var check := MoveCheck.new(def)
	assert_false(check.move_ok(Vector3.ZERO, Vector3(500, 0, 0), 1.0 / 60.0))
	assert_false(check.move_ok(Vector3.ZERO, Vector3(0, 300, 0), 1.0))


func test_client_cannot_claim_more_time_than_passed() -> void:
	assert_almost_eq(MoveCheck.move_seconds(60, 60, 60.0), 1.0, 0.0001)
	assert_almost_eq(MoveCheck.move_seconds(30, 60, 60.0), 0.5, 0.0001, "the client's own count is used")
	assert_almost_eq(MoveCheck.move_seconds(6000, 60, 60.0), 1.0 + MoveCheck.CLOCK_SLACK, 0.0001)
	assert_eq(MoveCheck.move_seconds(-5, 60, 60.0), 0.0)


func test_buried() -> void:
	assert_true(MoveCheck.is_buried(-5.0))
	assert_false(MoveCheck.is_buried(-0.5), "touching the ground is fine")
	assert_false(MoveCheck.is_buried(3.0))

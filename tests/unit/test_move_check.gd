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


func _air_state(vy: float, speed: float, flapping: bool) -> DragonState:
	var s := DragonState.new()
	s.mode = DragonMode.AIR
	s.velocity = Vector3(speed, vy, 0.0)
	s.flapping = flapping
	return s


func test_flapping_is_fine_until_exhausted_long_enough() -> void:
	var flap := _air_state(def.flap_climb, def.flap_speed, true)
	assert_true(MoveCheck.flap_ok(def, -1.0, flap, flap, def.flap_climb), "not exhausted")
	assert_true(MoveCheck.flap_ok(def, MoveCheck.FLAP_GRACE * 0.5, flap, flap, def.flap_climb), "the client may not know yet")
	assert_false(MoveCheck.flap_ok(def, MoveCheck.FLAP_GRACE + 0.1, flap, flap, def.flap_climb), "it has had time to stop")


func test_exhausted_gliding_and_swooping_pass_but_climbing_does_not() -> void:
	var t := MoveCheck.FLAP_GRACE + 1.0
	var glide := _air_state(-def.glide_sink, def.glide_speed, false)
	assert_true(MoveCheck.flap_ok(def, t, glide, glide, -def.glide_sink))
	var swoop := _air_state(4.0, def.dive_speed, false)
	assert_true(MoveCheck.flap_ok(def, t, swoop, swoop, 4.0), "speed from a dive gives lift")
	var hidden_flap := _air_state(0.0, def.glide_speed, false)
	assert_false(MoveCheck.flap_ok(def, t, hidden_flap, hidden_flap, def.flap_climb), "rising without speed and without the flag")
	var walk := DragonState.new()
	assert_true(MoveCheck.flap_ok(def, t, walk, walk, 3.0), "walking uphill is not flying")


func test_one_bump_does_not_look_like_a_climb_but_a_steady_climb_does() -> void:
	var t := MoveCheck.FLAP_GRACE + 1.0
	var glide := _air_state(0.0, def.glide_speed, false)
	var climb := MoveCheck.smooth_climb(0.0, glide, glide, 3.0)
	assert_true(MoveCheck.flap_ok(def, t, glide, glide, climb), "one tick bumped up 3 m/s")
	for i in 10:
		climb = MoveCheck.smooth_climb(climb, glide, glide, def.flap_climb)
	assert_false(MoveCheck.flap_ok(def, t, glide, glide, climb), "climbing at flap rate for 10 reports")
	var ground := DragonState.new()
	assert_eq(MoveCheck.smooth_climb(climb, glide, ground, 5.0), 0.0, "landing resets it")

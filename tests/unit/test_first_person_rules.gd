extends GutTest

const MAX := DragonAnimator.LOOK_YAW_MAX


func test_view_follows_look_within_head_reach() -> void:
	assert_almost_eq(FirstPersonRules.view_yaw(0.5, 1.2), 1.2, 1e-5)
	assert_almost_eq(FirstPersonRules.view_yaw(0.0, -1.0), -1.0, 1e-5)


func test_view_stops_where_the_head_stops() -> void:
	assert_almost_eq(FirstPersonRules.view_yaw(0.0, 2.2), MAX, 1e-5)
	assert_almost_eq(FirstPersonRules.view_yaw(0.0, -2.2), -MAX, 1e-5)


func test_view_wraps_round_pi() -> void:
	# Body facing just short of +PI, look just past it (-PI side): a small turn.
	var v := FirstPersonRules.view_yaw(3.0, -3.0)
	assert_almost_eq(angle_difference(3.0, v), TAU - 6.0, 1e-5)


func test_looking_behind_faces_forward() -> void:
	assert_almost_eq(FirstPersonRules.view_yaw(0.4, 0.4 + PI), 0.4, 1e-5)


func test_look_is_held_to_the_view_unless_backing() -> void:
	assert_almost_eq(FirstPersonRules.look_yaw(0.0, 2.2, false), MAX, 1e-5)
	# Backing up: the dragon turns round toward the back of the look; the
	# look stays where it was so the body does not chase it.
	assert_almost_eq(FirstPersonRules.look_yaw(0.0, PI, true), PI, 1e-5)


func test_mouse_turn_starts_from_the_view_and_stops_at_reach() -> void:
	# Look was behind (after backing): the turn starts from straight ahead.
	assert_almost_eq(FirstPersonRules.turned(0.0, PI, 0.1), 0.1, 1e-5)
	assert_almost_eq(FirstPersonRules.turned(0.0, 1.5, 1.0), MAX, 1e-5)
	assert_almost_eq(FirstPersonRules.turned(0.0, -1.5, -1.0), -MAX, 1e-5)

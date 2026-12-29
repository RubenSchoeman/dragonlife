extends GutTest

const STEP := 1.0 / 60.0
const DRY := -1000.0

var def: DragonDef
var motion: DragonMotion
var input: DragonInput


func before_each() -> void:
	def = DragonDef.new()
	motion = DragonMotion.new(def)
	input = DragonInput.new()


## Steps the rules on an endless flat floor (or in the open air).
func run_for(seconds: float, on_floor: bool = true) -> void:
	for i in int(seconds / STEP):
		motion.step(input, on_floor, DRY, STEP)


## Steps the rules in deep water, starting with the feet `depth` metres under
## the surface. Returns the depth at the end.
func run_in_water(seconds: float, depth: float) -> float:
	for i in int(seconds / STEP):
		motion.step(input, false, depth, STEP)
		depth -= motion.velocity.y * STEP
	return depth


func test_input_direction_is_relative_to_the_look_direction() -> void:
	input.move = Vector2(0.0, 1.0)
	assert_almost_eq(input.wanted_direction(), Vector3(0.0, 0.0, -1.0), Vector3.ONE * 0.001, "forward is -Z at yaw 0")
	input.look_yaw = PI * 0.5
	assert_almost_eq(input.wanted_direction(), Vector3(-1.0, 0.0, 0.0), Vector3.ONE * 0.001, "positive yaw turns left")
	input.move = Vector2(1.0, 0.0)
	assert_almost_eq(input.wanted_direction(), Vector3(0.0, 0.0, -1.0), Vector3.ONE * 0.001, "right of looking left is -Z")
	input.move = Vector2(1.0, 1.0)
	assert_almost_eq(input.wanted_direction().length(), 1.0, 0.001, "diagonals are not faster")


func test_stands_still_without_input() -> void:
	run_for(1.0)
	assert_eq(motion.velocity, Vector3.ZERO)
	assert_eq(motion.mode, DragonMode.GROUND)


func test_walks_and_runs_at_the_def_speeds() -> void:
	input.move = Vector2(0.0, 1.0)
	run_for(2.0)
	assert_almost_eq(motion.horizontal_speed(), def.walk_speed, 0.01)
	assert_almost_eq(motion.velocity.normalized(), Vector3(0.0, 0.0, -1.0), Vector3.ONE * 0.001)
	input.sprint = true
	run_for(2.0)
	assert_almost_eq(motion.horizontal_speed(), def.run_speed, 0.01)
	input.move = Vector2.ZERO
	run_for(1.0)
	assert_almost_eq(motion.horizontal_speed(), 0.0, 0.01, "stops when the keys are released")


func test_body_turns_toward_the_wanted_direction_at_a_limited_rate() -> void:
	input.move = Vector2(-1.0, 0.0)  # left of the camera = yaw +90 degrees
	motion.step(input, true, DRY, STEP)
	assert_almost_eq(motion.yaw, def.ground_turn_rate * STEP, 0.0001)
	assert_almost_eq(motion.turn_rate, def.ground_turn_rate, 0.001)
	run_for(2.0)
	assert_almost_eq(motion.yaw, PI * 0.5, 0.001)
	assert_almost_eq(motion.turn_rate, 0.0, 0.001)
	assert_almost_eq(motion.forward(), Vector3(-1.0, 0.0, 0.0), Vector3.ONE * 0.001)


func test_looking_around_does_not_turn_or_move_a_standing_dragon() -> void:
	input.look_yaw = 2.0
	input.look_pitch = 0.5
	run_for(1.0)
	assert_eq(motion.yaw, 0.0)
	assert_eq(motion.velocity, Vector3.ZERO)


func test_turns_round_before_walking_the_other_way() -> void:
	input.move = Vector2(0.0, -1.0)
	run_for(0.2)
	assert_lt(motion.horizontal_speed(), 1.0, "barely moves while facing the wrong way")
	run_for(2.0)
	assert_almost_eq(absf(motion.yaw), PI, 0.01)
	assert_almost_eq(motion.horizontal_speed(), def.walk_speed, 0.01)


func test_a_short_drop_stays_in_ground_mode() -> void:
	run_for(0.2, false)
	assert_almost_eq(motion.velocity.y, -def.gravity * 0.2, 0.5)
	assert_eq(motion.mode, DragonMode.GROUND)
	run_for(0.1, true)
	assert_eq(motion.velocity.y, 0.0)


func test_a_long_fall_opens_the_wings() -> void:
	run_for(def.fall_grace + 0.1, false)
	assert_eq(motion.mode, DragonMode.AIR)
	assert_false(motion.flapping)


func test_flap_takes_off_and_climbs_straight_up() -> void:
	input.flap = true
	motion.step(input, true, DRY, STEP)
	assert_eq(motion.mode, DragonMode.AIR)
	assert_gt(motion.velocity.y, def.takeoff_speed * 0.9)
	assert_true(motion.flapping)
	run_for(3.0, false)
	assert_almost_eq(motion.velocity.y, def.flap_climb, 0.01)
	assert_almost_eq(motion.horizontal_speed(), 0.0, 0.01, "no direction held: hover")


func test_cannot_take_off_or_climb_when_flapping_is_not_allowed() -> void:
	motion.flap_allowed = false
	input.flap = true
	run_for(1.0)
	assert_eq(motion.mode, DragonMode.GROUND)
	motion.mode = DragonMode.AIR
	run_for(3.0, false)
	assert_false(motion.flapping)
	assert_lt(motion.velocity.y, 0.0, "it can still glide down")


func test_flapping_forward_reaches_flap_speed_and_sprint_is_faster() -> void:
	motion.mode = DragonMode.AIR
	input.flap = true
	input.move = Vector2(0.0, 1.0)
	run_for(5.0, false)
	assert_almost_eq(motion.horizontal_speed(), def.flap_speed, 0.01)
	input.sprint = true
	run_for(5.0, false)
	assert_almost_eq(motion.horizontal_speed(), def.flap_sprint_speed, 0.01)


func test_releasing_flap_glides_forward_and_slowly_down() -> void:
	motion.mode = DragonMode.AIR
	run_for(25.0, false)
	assert_almost_eq(motion.horizontal_speed(), def.glide_speed, 0.1, "glides without any key held")
	assert_almost_eq(motion.velocity.y, -def.glide_sink, 0.1)
	assert_eq(motion.mode, DragonMode.AIR)


func test_stalls_when_gliding_too_slowly() -> void:
	motion.mode = DragonMode.AIR
	run_for(0.6, false)
	assert_lt(motion.velocity.y, -def.glide_sink * 1.5, "drops faster than a glide until it has speed")


func test_dive_is_fast_and_its_speed_fades_after() -> void:
	motion.mode = DragonMode.AIR
	run_for(10.0, false)
	input.descend = true
	run_for(25.0, false)
	assert_gt(motion.horizontal_speed(), def.dive_speed * 0.95, "the dive key dives fast")
	assert_almost_eq(motion.velocity.y / motion.horizontal_speed(), -def.dive_sink / def.dive_speed, 0.01, "at the dive's angle")
	input.descend = false
	run_for(40.0, false)
	assert_almost_eq(motion.horizontal_speed(), def.glide_speed, 0.1, "the extra speed fades")
	assert_almost_eq(motion.velocity.y, -def.glide_sink, 0.1)


func test_move_back_brakes_in_the_air_without_turning_round() -> void:
	motion.mode = DragonMode.AIR
	run_for(4.0, false)
	input.move = Vector2(0.0, -1.0)
	run_for(3.0, false)
	assert_almost_eq(motion.horizontal_speed(), def.brake_speed, 0.01)
	assert_almost_eq(motion.velocity.y, -def.brake_sink, 0.01)
	assert_eq(motion.yaw, 0.0)


func test_air_turns_are_wider_than_ground_turns() -> void:
	motion.mode = DragonMode.AIR
	run_for(25.0, false)
	input.move = Vector2(-1.0, 0.0)
	motion.step(input, false, DRY, STEP)
	assert_almost_eq(motion.turn_rate, def.air_turn_rate, 0.01)
	assert_lt(def.air_turn_rate, def.ground_turn_rate)
	run_for(3.0, false)
	assert_almost_eq(motion.yaw, PI * 0.5, 0.01)
	assert_almost_eq(motion.velocity.normalized().x, -1.0, 0.05, "flies where it faces")


func test_lands_when_it_touches_the_ground_unless_flapping() -> void:
	motion.mode = DragonMode.AIR
	run_for(2.0, false)
	input.flap = true
	run_for(0.1, true)
	assert_eq(motion.mode, DragonMode.AIR, "flapping against the ground keeps flying")
	input.flap = false
	motion.step(input, true, DRY, STEP)
	assert_eq(motion.mode, DragonMode.GROUND)
	run_for(1.5, true)
	assert_almost_eq(motion.horizontal_speed(), 0.0, 0.01, "runs out its speed after landing")


func test_wading_in_deep_enough_starts_swimming() -> void:
	input.move = Vector2(0.0, 1.0)
	motion.step(input, true, def.float_depth - 0.1, STEP)
	assert_eq(motion.mode, DragonMode.GROUND, "shallow water is walked through")
	motion.step(input, true, def.float_depth + 0.1, STEP)
	assert_eq(motion.mode, DragonMode.SWIM)


func test_floats_at_float_depth() -> void:
	motion.mode = DragonMode.SWIM
	var depth := run_in_water(6.0, 5.0)
	assert_almost_eq(depth, def.float_depth, 0.05, "rises to the surface")
	assert_almost_eq(motion.velocity.y, 0.0, 0.05)
	depth = run_in_water(3.0, 0.8)
	assert_almost_eq(depth, def.float_depth, 0.05, "settles down into the water")
	assert_eq(motion.mode, DragonMode.SWIM)


func test_swims_at_swim_speed_and_sprints() -> void:
	motion.mode = DragonMode.SWIM
	input.move = Vector2(0.0, 1.0)
	run_in_water(3.0, def.float_depth)
	assert_almost_eq(motion.horizontal_speed(), def.swim_speed, 0.01)
	input.sprint = true
	run_in_water(3.0, def.float_depth)
	assert_almost_eq(motion.horizontal_speed(), def.swim_sprint_speed, 0.01)


func test_descend_swims_down_and_flap_swims_back_up() -> void:
	motion.mode = DragonMode.SWIM
	input.descend = true
	var depth := run_in_water(3.0, def.float_depth)
	assert_gt(depth, def.float_depth + 6.0)
	input.descend = false
	input.flap = true
	motion.flap_allowed = false  # swimming up needs no wing beats
	depth = run_in_water(1.0, depth)
	assert_almost_eq(motion.velocity.y, def.swim_vertical_speed, 0.01)
	assert_false(motion.flapping)
	assert_eq(motion.mode, DragonMode.SWIM)


func test_flap_at_the_surface_takes_off() -> void:
	motion.mode = DragonMode.SWIM
	run_in_water(1.0, def.float_depth)
	input.flap = true
	var depth := run_in_water(1.0, def.float_depth)
	assert_eq(motion.mode, DragonMode.AIR)
	assert_lt(depth, -3.0, "well clear of the water after a second")


func test_cannot_take_off_from_water_when_flapping_is_not_allowed() -> void:
	motion.mode = DragonMode.SWIM
	motion.flap_allowed = false
	input.flap = true
	var depth := run_in_water(2.0, def.float_depth)
	assert_eq(motion.mode, DragonMode.SWIM)
	assert_almost_eq(depth, def.float_depth, 0.05)


func test_walks_out_when_the_bottom_comes_up() -> void:
	motion.mode = DragonMode.SWIM
	input.move = Vector2(0.0, 1.0)
	motion.step(input, true, def.float_depth - 0.1, STEP)
	assert_eq(motion.mode, DragonMode.SWIM, "touching bottom while still afloat keeps swimming")
	motion.step(input, true, def.float_depth - 0.5, STEP)
	assert_eq(motion.mode, DragonMode.GROUND)


func test_gliding_into_water_starts_swimming_and_slows_down() -> void:
	motion.mode = DragonMode.AIR
	run_for(4.0, false)
	motion.step(input, false, def.float_depth + 0.2, STEP)
	assert_eq(motion.mode, DragonMode.SWIM)
	assert_lt(motion.horizontal_speed(), def.glide_speed * 0.5)
	var depth := run_in_water(6.0, def.float_depth + 0.2)
	assert_almost_eq(depth, def.float_depth, 0.05)
	assert_almost_eq(motion.horizontal_speed(), 0.0, 0.01)


func test_no_running_when_sprint_is_not_allowed() -> void:
	motion.sprint_allowed = false
	input.move = Vector2(0.0, 1.0)
	input.sprint = true
	run_for(3.0)
	assert_almost_eq(motion.horizontal_speed(), def.walk_speed, 0.05)
	motion.sprint_allowed = true
	run_for(3.0)
	assert_almost_eq(motion.horizontal_speed(), def.run_speed, 0.05)


func test_a_limp_dragon_falls_instead_of_gliding() -> void:
	motion.mode = DragonMode.AIR
	motion.velocity = Vector3(0.0, 0.0, -def.glide_speed)
	motion.limp = true
	motion.flap_allowed = false  # as Dragon sets it for the dead
	input.flap = true
	input.move = Vector2(0.0, 1.0)
	run_for(1.0, false)
	assert_false(motion.flapping, "a limp dragon does not beat its wings")
	assert_lt(motion.velocity.y, -def.gravity * 0.9, "it falls with gravity")
	assert_lt(motion.horizontal_speed(), def.glide_speed, "and slows down")
	run_for(0.1, true)
	assert_eq(motion.mode, DragonMode.GROUND, "it lands where it hits")


## Height (m) gained over `seconds` of gliding in the open air.
func climb_for(seconds: float) -> float:
	var y := 0.0
	for i in int(seconds / STEP):
		motion.step(input, false, DRY, STEP)
		y += motion.velocity.y * STEP
	return y


func test_flying_forward_the_mouse_steers_up_and_down() -> void:
	input.player_flight = true
	motion.mode = DragonMode.AIR
	run_for(25.0, false)
	input.move = Vector2(0.0, 1.0)
	input.look_pitch = DragonMotion.NOSE_DEADZONE * 0.5
	run_for(1.0, false)
	assert_almost_eq(motion.velocity.y, -def.glide_sink, 0.1, "near level: a plain glide")
	input.look_pitch = -DragonMotion.NOSE_FULL_DOWN
	run_for(25.0, false)
	assert_lt(motion.horizontal_speed(), 1.0, "looking all the way down: straight down")
	assert_lt(motion.velocity.y, -def.dive_speed, "fast")
	input.look_pitch = DragonMotion.NOSE_FULL
	run_for(1.5, false)
	assert_gt(motion.velocity.y, 3.0, "looking up pulls out of a straight dive and climbs")
	assert_lte(motion.velocity.y, DragonMotion.max_glide_climb(def, motion.horizontal_speed()) + 0.01, "no steeper than the steepest path")


func test_a_glide_climb_costs_speed_and_ends_in_a_stall() -> void:
	input.player_flight = true
	motion.mode = DragonMode.AIR
	run_for(8.0, false)
	input.move = Vector2(0.0, 1.0)
	input.look_pitch = DragonMotion.NOSE_FULL
	var speeds: Array[float] = []
	for i in 6:
		run_for(0.5, false)
		speeds.append(Vector2(motion.horizontal_speed(), motion.velocity.y).length())
	assert_lt(speeds[5], speeds[0], "climbing slows it")
	# Holding the nose up: it cannot stay up; the nose drops and it sinks.
	assert_lt(climb_for(20.0), 0.0, "held nose up for 20 s it loses height")


func test_gliding_never_gains_height_for_free() -> void:
	# Dive, then pull up, again and again: each round ends lower.
	input.player_flight = true
	motion.mode = DragonMode.AIR
	run_for(8.0, false)
	input.move = Vector2(0.0, 1.0)
	var height := 0.0
	for round in 5:
		input.look_pitch = -DragonMotion.NOSE_FULL
		height += climb_for(3.0)
		input.look_pitch = DragonMotion.NOSE_FULL
		height += climb_for(3.0)
	input.look_pitch = 0.0
	height += climb_for(10.0)
	assert_lt(height, 0.0, "five dives and climbs end %.1f m lower" % height)
	# Gliding never costs stamina: only flapping does.
	assert_false(motion.flapping)


## Stoops straight down to stoop speed, pulls up and holds the nose up:
## [height gained after the pull-up's lowest point, speed 2 s into the climb].
func zoom_climb(d: DragonDef) -> Array:
	motion = DragonMotion.new(d)
	input.player_flight = true
	motion.mode = DragonMode.AIR
	motion.velocity = Vector3(0.0, -d.stoop_speed, -1.0)
	input.move = Vector2(0.0, 1.0)
	input.look_pitch = DragonMotion.NOSE_FULL
	var y := 0.0
	var lowest := 0.0
	var climbing_for := 0.0
	var speed_at_2s := 0.0
	for i in int(12.0 / STEP):
		motion.step(input, false, DRY, STEP)
		y += motion.velocity.y * STEP
		lowest = minf(lowest, y)
		if motion.velocity.y > 0.0:
			climbing_for += STEP
			if speed_at_2s == 0.0 and climbing_for >= 2.0:
				speed_at_2s = motion.velocity.length()
	return [y - lowest, speed_at_2s]


func test_a_zoom_climb_out_of_a_stoop_keeps_its_speed_a_while() -> void:
	var plain := zoom_climb(def)
	gut.p("zoom climb: %.0f m up, %.1f m/s after 2 s climbing" % plain)
	assert_gt(plain[1], def.glide_speed * 2.0, "2 s into the climb still more than twice a glide's speed")
	assert_gt(plain[0], 75.0, "and it wins back a good height")
	var full_drag := def.duplicate() as DragonDef
	full_drag.zoom_drag = 1.0
	var old := zoom_climb(full_drag)
	gut.p("full drag: %.0f m up, %.1f m/s after 2 s climbing" % old)
	assert_gt(plain[0], old[0] + 20.0, "zoom drag keeps speed up the climb")
	var sleek := def.duplicate() as DragonDef
	sleek.zoom_drag = def.zoom_drag * 0.4
	var s5 := zoom_climb(sleek)
	gut.p("sleek wings rank 5: %.0f m up, %.1f m/s after 2 s climbing" % s5)
	assert_gt(s5[0], plain[0] + 4.0, "less zoom drag (Sleek Wings) climbs higher")
	assert_lt(zoom_climb(sleek)[0], def.stoop_speed * def.stoop_speed / (2.0 * def.gravity), "never above what the speed is worth")


func test_too_slow_the_glider_drops_its_nose() -> void:
	motion.mode = DragonMode.AIR
	motion.velocity = Vector3(0.0, 0.0, -2.0)
	run_for(0.5, false)
	assert_lt(motion.velocity.y, -1.0, "slow: it drops to gain speed")
	run_for(30.0, false)
	assert_almost_eq(motion.horizontal_speed(), def.glide_speed, 0.1, "and settles into a glide")


func test_the_mouse_does_not_steer_without_the_forward_key() -> void:
	input.player_flight = true
	assert_eq(DragonMotion.nose_of(input), 0.0)
	input.look_pitch = -1.0
	assert_eq(DragonMotion.nose_of(input), 0.0, "no forward key: looking about is free")
	input.move = Vector2(0.0, 1.0)
	assert_eq(DragonMotion.nose_of(input), -1.0)
	input.player_flight = false
	assert_eq(DragonMotion.nose_of(input), 0.0, "bots and NPCs aim their heads instead")


func test_tucked_wings_stoop_far_faster_and_lose_height_fast() -> void:
	motion.mode = DragonMode.AIR
	run_for(25.0, false)
	input.tuck = true
	var dropped := -climb_for(3.0)
	assert_true(motion.tucked)
	assert_gt(dropped, def.glide_sink * 3.0 * 4.0, "tucked it drops fast (%.0f m in 3 s)" % dropped)
	run_for(20.0, false)
	var stoop := motion.velocity.length()
	assert_almost_eq(stoop, def.stoop_speed, 0.5, "and reaches stoop speed")
	input.tuck = false
	run_for(0.5, false)
	assert_false(motion.tucked)
	var open := DragonMotion.new(def)
	open.mode = DragonMode.AIR
	var down := DragonInput.new()
	down.descend = true
	for i in int(25.0 / STEP):
		open.step(down, false, DRY, STEP)
	assert_lt(open.velocity.length(), stoop * 0.8, "a plain dive is much slower than a stoop")


func test_flapping_untucks() -> void:
	motion.mode = DragonMode.AIR
	input.tuck = true
	input.flap = true
	run_for(0.5, false)
	assert_false(motion.tucked)


func test_a_and_d_bank_into_a_turn_for_the_player() -> void:
	input.player_flight = true
	motion.mode = DragonMode.AIR
	run_for(25.0, false)
	input.move = Vector2(-1.0, 0.0)  # A
	run_for(0.2, false)
	assert_gt(motion.roll, 0.0, "A rolls left")
	assert_lt(motion.roll, DragonMotion.MAX_BANK, "rolling takes time")
	run_for(2.0, false)
	assert_almost_eq(motion.roll, DragonMotion.MAX_BANK, 0.001, "and holds the bank")
	assert_gt(motion.turn_rate, 0.3, "banked, it turns left")
	assert_gt(motion.bank_turn, 0.5, "the camera is told how far")
	input.move = Vector2.ZERO
	run_for(1.0, false)
	assert_almost_eq(motion.roll, 0.0, 0.001, "letting go levels out")
	assert_almost_eq(motion.turn_rate, 0.0, 0.001)
	input.move = Vector2(1.0, 0.0)  # D
	run_for(1.0, false)
	assert_lt(motion.roll, 0.0, "D rolls right")


func test_bots_still_turn_with_a_and_d_in_the_air() -> void:
	motion.mode = DragonMode.AIR
	run_for(25.0, false)
	input.move = Vector2(-1.0, 0.0)
	run_for(0.5, false)
	assert_eq(motion.roll, 0.0)
	assert_gt(motion.turn_rate, 0.1)


func test_the_player_flapping_forward_flies_where_it_looks() -> void:
	input.player_flight = true
	motion.mode = DragonMode.AIR
	input.move = Vector2(0.0, 1.0)
	input.flap = true
	run_for(6.0, false)
	assert_almost_eq(motion.horizontal_speed(), def.flap_cruise_speed, 0.01, "level: just faster")
	assert_gt(def.flap_cruise_speed, def.glide_speed, "faster than a glide")
	assert_almost_eq(motion.velocity.y, 0.0, 0.01, "and level, not climbing")
	input.look_pitch = 1.2
	run_for(8.0, false)
	assert_almost_eq(motion.velocity.y, def.flap_climb, 0.01, "looking up climbs at its climb speed, no faster")
	var aim := DragonMotion.look_angle(input)
	assert_almost_eq(motion.horizontal_speed(), def.flap_cruise_speed * cos(aim), 0.05, "along the look")
	input.look_pitch = -0.6
	run_for(4.0, false)
	assert_lt(motion.velocity.y, -5.0, "looking down flies down")


func test_hovering_still_climbs_straight_up() -> void:
	input.player_flight = true
	motion.mode = DragonMode.AIR
	input.flap = true
	run_for(4.0, false)
	assert_almost_eq(motion.velocity.y, def.flap_climb, 0.01)
	assert_almost_eq(motion.horizontal_speed(), 0.0, 0.01)


func after_each() -> void:
	DragonMotion.drift_scale = 1.0


## Angle (rad) between the heading and the horizontal path (+: path right of heading).
func path_lag() -> float:
	var travel := Vector3(motion.velocity.x, 0.0, motion.velocity.z).normalized()
	return travel.signed_angle_to(motion.forward(), Vector3.UP)


func test_a_banked_turn_drifts_wide_and_then_catches_up() -> void:
	input.player_flight = true
	motion.mode = DragonMode.AIR
	run_for(25.0, false)
	assert_almost_eq(path_lag(), 0.0, 0.001, "straight flight: no drift")
	input.move = Vector2(-1.0, 0.0)  # A: turn left
	run_for(2.0, false)
	var lag := path_lag()
	assert_gt(lag, 0.1, "the path lags behind the heading: the body slides wide")
	assert_lte(lag, DragonMotion.MAX_DRIFT_ANGLE + 0.0001, "but never sideways")
	assert_almost_eq(motion.horizontal_speed(), def.glide_speed, 1.5, "drift keeps the speed")
	input.move = Vector2.ZERO
	run_for(3.0, false)
	assert_almost_eq(path_lag(), 0.0, 0.01, "level again: the path catches up")


func test_no_drift_when_turned_off() -> void:
	input.player_flight = true
	motion.mode = DragonMode.AIR
	run_for(25.0, false)
	DragonMotion.drift_scale = 0.0
	input.move = Vector2(-1.0, 0.0)
	run_for(2.0, false)
	assert_almost_eq(path_lag(), 0.0, 0.001, "drift_scale 0")
	DragonMotion.drift_scale = 1.0
	def.air_drift = 0.0
	run_for(1.0, false)
	assert_almost_eq(path_lag(), 0.0, 0.001, "air_drift 0")


func test_more_drift_scale_drifts_more() -> void:
	var lags: Array[float] = []
	for scale in [0.5, 2.0]:
		before_each()
		DragonMotion.drift_scale = scale
		input.player_flight = true
		motion.mode = DragonMode.AIR
		run_for(25.0, false)
		input.move = Vector2(-1.0, 0.0)
		run_for(2.0, false)
		lags.append(path_lag())
	assert_gt(lags[1], lags[0])


func test_drift_is_less_when_slow_and_none_hovering() -> void:
	assert_almost_eq(DragonMotion.drift_time(def, 0.0), 0.0, 0.0001)
	assert_almost_eq(DragonMotion.drift_time(def, def.glide_speed * 0.5), def.air_drift * 0.5, 0.0001)
	assert_almost_eq(DragonMotion.drift_time(def, def.glide_speed * 3.0), def.air_drift, 0.0001)
	assert_almost_eq(DragonMotion.drift_slip(0.3, 0.5, 0.5), 0.3 * exp(-1.0), 0.0001)
	assert_almost_eq(DragonMotion.drift_slip(2.0, 1.0, 0.01), DragonMotion.MAX_DRIFT_ANGLE, 0.0001)


# --- Smooth slow mouse turns in flight (fix/movement-smoothness) ------------

## Flies a player's dragon `ticks` ticks while its look turns by
## `counts[i % size] × 0.003` rad a tick; returns each tick's turn rate.
func _fly_turn(counts: Array, ticks: int) -> PackedFloat32Array:
	var m := DragonMotion.new(DragonDef.new())
	m.mode = DragonMode.AIR
	m.velocity = Vector3(0.0, 0.0, -m.def.glide_speed)
	var input := DragonInput.new()
	input.player_flight = true
	input.move = Vector2(0.0, 1.0)
	input.flap = true
	var rates := PackedFloat32Array()
	for i in ticks:
		input.look_yaw = wrapf(input.look_yaw + counts[i % counts.size()] * 0.003, -PI, PI)
		m.step(input, false, -1000.0, 1.0 / 60.0)
		rates.append(m.turn_rate)
	return rates


func test_a_slow_uneven_mouse_turn_turns_the_heading_evenly() -> void:
	var rates := _fly_turn([0, 2, 1, 0, 3, 1, 2, 0, 1], 240)
	var low := INF
	var high := -INF
	for r in rates.slice(120):
		low = minf(low, r)
		high = maxf(high, r)
	var mean := 0.003 * 10.0 / 9.0 * 60.0  # the look's own rate (rad/s)
	assert_gt(low, mean * 0.6, "never drops far below the look's rate (%.3f)" % low)
	assert_lt(high, mean * 1.4, "never jumps far above it (%.3f)" % high)


func test_a_bot_still_turns_straight_to_its_look() -> void:
	var m := DragonMotion.new(DragonDef.new())
	m.mode = DragonMode.AIR
	m.velocity = Vector3(0.0, 0.0, -m.def.glide_speed)
	var input := DragonInput.new()
	input.move = Vector2(0.0, 1.0)
	input.look_yaw = 0.01
	m.step(input, false, -1000.0, 1.0 / 60.0)
	assert_almost_eq(m.yaw, 0.01, 0.0001, "no easing for bots and NPCs")

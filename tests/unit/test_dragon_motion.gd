extends GutTest

const STEP := 1.0 / 60.0

var def: DragonDef
var motion: DragonMotion
var input: DragonInput


func before_each() -> void:
	def = DragonDef.new()
	motion = DragonMotion.new(def)
	input = DragonInput.new()


## Steps the rules on an endless flat floor.
func run_for(seconds: float, on_floor: bool = true) -> void:
	for i in int(seconds / STEP):
		motion.step(input, on_floor, STEP)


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
	motion.step(input, true, STEP)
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


func test_falls_when_there_is_no_floor() -> void:
	run_for(0.2, false)
	assert_almost_eq(motion.velocity.y, -def.gravity * 0.2, 0.5)
	run_for(0.1, true)
	assert_eq(motion.velocity.y, 0.0)

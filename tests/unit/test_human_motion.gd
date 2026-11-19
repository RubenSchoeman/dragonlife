extends GutTest
## HumanMotion: how a human player walks, runs, jumps, falls and swims
## (docs/design/human_player.md, Part B).

const DT := 1.0 / 60.0

var def := HumanPlayerDef.default_def()


func _keys(forward: float = 0.0, sprint: bool = false) -> DragonInput:
	var i := DragonInput.new()
	i.move = Vector2(0.0, forward)
	i.sprint = sprint
	return i


func _run(m: HumanMotion, input: DragonInput, seconds: float, on_floor: bool = true, submersion: float = -1000.0) -> void:
	for i in roundi(seconds / DT):
		m.step(input, on_floor, submersion, DT)


func test_walk_and_run_speeds() -> void:
	var m := HumanMotion.new(def)
	_run(m, _keys(1.0), 1.0)
	assert_almost_eq(m.horizontal_speed(), def.walk_speed, 0.01, "walks")
	assert_eq(m.mode, DragonMode.GROUND)
	_run(m, _keys(1.0, true), 1.0)
	assert_almost_eq(m.horizontal_speed(), def.run_speed, 0.01, "runs with sprint held")
	m.sprint_allowed = false
	_run(m, _keys(1.0, true), 1.0)
	assert_almost_eq(m.horizontal_speed(), def.walk_speed, 0.01, "exhausted, it walks")
	_run(m, _keys(), 1.0)
	assert_almost_eq(m.horizontal_speed(), 0.0, 0.01, "stops when let go")


func test_turns_to_face_its_way() -> void:
	var m := HumanMotion.new(def)
	var i := _keys(1.0)
	i.look_yaw = PI * 0.5
	_run(m, i, 1.0)
	assert_almost_eq(m.yaw, PI * 0.5, 0.01, "faces where it walks")
	assert_lt(m.velocity.x, -1.0, "yaw +90 degrees walks toward -X")
	var back := _keys(-1.0)
	back.look_yaw = PI * 0.5
	_run(m, back, 1.0)
	assert_almost_eq(absf(angle_difference(m.yaw, -PI * 0.5)), 0.0, 0.01, "turns round to walk back")


func test_jump() -> void:
	var m := HumanMotion.new(def)
	var i := _keys()
	i.flap = true
	m.step(i, true, -1000.0, DT)
	assert_true(m.jumped, "a press on the ground jumps")
	assert_eq(m.mode, DragonMode.AIR)
	assert_almost_eq(m.velocity.y, def.jump_speed, 0.001)
	m.step(i, false, -1000.0, DT)
	assert_false(m.jumped, "holding the key does not jump again")
	var y := (def.jump_speed + m.velocity.y) * DT
	var height := y
	for k in 120:
		m.step(i, false, -1000.0, DT)
		y += m.velocity.y * DT
		height = maxf(height, y)
	assert_almost_eq(height, def.jump_speed * def.jump_speed / (2.0 * def.gravity), 0.1, "about v^2 / 2g high")
	var tired := HumanMotion.new(def)
	tired.sprint_allowed = false
	var press := _keys()
	press.flap = true
	tired.step(press, true, -1000.0, DT)
	assert_false(tired.jumped, "no jump when exhausted")


func test_falls_no_faster_than_its_limit() -> void:
	var m := HumanMotion.new(def)
	_run(m, _keys(), 5.0, false)
	assert_eq(m.mode, DragonMode.AIR)
	assert_almost_eq(m.velocity.y, -def.max_fall_speed, 0.01)
	_run(m, _keys(), DT, true)
	assert_eq(m.mode, DragonMode.GROUND, "lands")
	assert_eq(m.velocity.y, 0.0)


func test_swims_at_the_surface() -> void:
	var m := HumanMotion.new(def)
	_run(m, _keys(1.0), 2.0, false, def.float_depth + 0.5)
	assert_eq(m.mode, DragonMode.SWIM, "deep water: it swims")
	assert_almost_eq(m.horizontal_speed(), def.swim_speed, 0.05)
	assert_gt(m.velocity.y, 0.0, "below the surface it comes up")
	_run(m, _keys(1.0, true), 2.0, false, def.float_depth)
	assert_almost_eq(m.horizontal_speed(), def.swim_sprint_speed, 0.05, "sprint swims faster")
	assert_almost_eq(m.velocity.y, 0.0, 0.05, "at the surface it stays")
	var dive := _keys()
	dive.descend = true
	_run(m, dive, 1.0, false, def.float_depth)
	assert_lt(m.velocity.y, -0.5, "descend dives")
	_run(m, _keys(1.0), DT, true, 0.2)
	assert_eq(m.mode, DragonMode.GROUND, "walks out where the ground rises")

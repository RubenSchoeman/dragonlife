extends Scenario
## Owner play-test 2026-12-29 (fix/movement-smoothness): "make the dragon
## movement animation in the air with a mouse more smooth. The animation
## jitters when turning slow with a mouse." On the flat test level the
## dragon flies forward (W + flap) under the player's own controller while
## the camera turns slowly the way a mouse turns it: a few counts a frame,
## unevenly (0, 1, 2 or 3), as a slowly moved mouse sends them. Each drawn
## frame it notes the bank (body roll), the tail's swing and the drawn
## heading; a smooth turn changes them little from frame to frame.
## Only meaningful with a real renderer (the model is drawn there):
## `tools/screenshot.sh air_turn_smooth`.
const TAGS := ["visual"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const START_STAGE := &"adult"
## Mean mouse counts a frame, and the camera's turn per count (rad; the
## camera's default mouse_sensitivity).
const COUNTS := 1.5
const PER_COUNT := 0.003
## The bank may change at most this much (rad) between two frames, on
## average, in a steady slow turn.
const MAX_ROLL_STEP := 0.004


func timeout_seconds() -> float:
	return 90.0


func run() -> void:
	var d := dragon()
	DebugConsole.execute("creative on")
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	if is_headless():
		note("skipped", "needs the real renderer")
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	d.teleport(Vector3(0.0, TestLevelShape.GROUND + 30.0, 80.0), PI)
	var cam := main().dragon_camera
	cam.look_from_behind(PI)
	main().controller.enabled = true
	# W + Space, as the player flies (the controller reads the actions).
	Input.action_press("move_forward")
	Input.action_press("flap")
	await wait_seconds(2.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var rolls := PackedFloat32Array()
	var tails := PackedFloat32Array()
	var yaws := PackedFloat32Array()
	var t := 0.0
	while t < 4.0:
		# A slow mouse: whole counts, unevenly from frame to frame.
		var counts := 0
		var r := rng.randf()
		counts = 0 if r < 0.2 else (1 if r < 0.5 else (2 if r < 0.85 else 3))
		cam.yaw = wrapf(cam.yaw - counts * PER_COUNT, -PI, PI)
		await get_tree().process_frame
		t += get_process_delta_time()
		if t < 1.0:
			continue  # the turn gets going
		var a := d.model.animator
		rolls.append(a.body_roll)
		tails.append(a._tail_swing)
		var f := -d.get_global_transform_interpolated().basis.z
		yaws.append(atan2(-f.x, -f.z))
	Input.action_release("move_forward")
	Input.action_release("flap")
	main().controller.enabled = false
	var roll_step := _mean_step(rolls)
	var tail_step := _mean_step(tails)
	var yaw_rates := PackedFloat32Array()
	for i in range(1, yaws.size()):
		yaw_rates.append(angle_difference(yaws[i - 1], yaws[i]))
	note("roll_mean", snappedf(_mean(rolls), 0.001))
	note("roll_step", snappedf(roll_step, 0.0001))
	note("roll_reversals", _reversals(rolls))
	note("tail_step", snappedf(tail_step, 0.0001))
	note("yaw_rate_mean", snappedf(_mean(yaw_rates) * 60.0, 0.001))
	note("yaw_rate_step", snappedf(_mean_step(yaw_rates) * 60.0, 0.001))
	note("mode", d.motion.mode)
	check(d.motion.mode == DragonMode.AIR, "It flies the whole turn")
	check(absf(_mean(rolls)) > 0.01, "It banks into the turn (mean roll %.3f rad)" % _mean(rolls))
	check(roll_step < MAX_ROLL_STEP, "The bank changes smoothly frame to frame (mean step %.4f rad)" % roll_step)


static func _mean(a: PackedFloat32Array) -> float:
	var s := 0.0
	for x in a:
		s += x
	return s / maxf(a.size(), 1.0)


## Mean size of the change from one frame to the next.
static func _mean_step(a: PackedFloat32Array) -> float:
	var s := 0.0
	for i in range(1, a.size()):
		s += absf(a[i] - a[i - 1])
	return s / maxf(a.size() - 1, 1.0)


## How often the change turns round (up then down): a jitter count.
static func _reversals(a: PackedFloat32Array) -> int:
	var n := 0
	for i in range(2, a.size()):
		if (a[i] - a[i - 1]) * (a[i - 1] - a[i - 2]) < 0.0:
			n += 1
	return n

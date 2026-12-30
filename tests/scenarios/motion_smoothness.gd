extends Scenario
## Owner play-test 2026-12-29 (fix/movement-smoothness): "There is a lot of
## stuttering in the game". With vsync on, as the game runs, on the flat test
## level: the dragon runs straight, then flies straight, then flies a slow
## turn. Each drawn frame it notes how far the drawn dragon (its model, on
## the interpolated body) moved against the time the frame took, and where
## it sits in the view; a smooth picture moves it the same distance per
## second every frame and keeps it still in the view. Frame times only mean
## something with a real renderer (`tools/screenshot.sh motion_smoothness`).
const TAGS := ["visual"]

const TEST_LEVEL := true
const START_STAGE := &"adult"
## A frame's speed may stray this share from the stretch's median.
const SPEED_SLACK := 0.25
## Most frames (share) that may be uneven.
const MAX_UNEVEN := 0.05


func timeout_seconds() -> float:
	return 90.0


func run() -> void:
	var d := dragon()
	if not is_headless():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	DebugConsole.execute("creative on")  # no stamina: the sprint holds its speed
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	for pass_no in 2:
		await _all(d, "" if pass_no == 0 else "again_")


func _all(d: Dragon, prefix: String) -> void:
	d.input.clear()
	d.teleport(Vector3(0.0, TestLevelShape.GROUND + 0.5, 60.0), PI)  # south, open ground
	await wait_for_landing(10.0)
	# The body's own motion per physics tick while running.
	var ticks := []
	var lp := d.global_position
	for i in 90:
		d.input.move = Vector2(0.0, 1.0)
		d.input.sprint = true
		d.input.look_yaw = PI
		await get_tree().physics_frame
		var step := d.global_position - lp
		lp = d.global_position
		if i >= 60 and prefix == "":
			ticks.append([snappedf(step.length() * Engine.physics_ticks_per_second, 0.1), snappedf(step.y * 1000.0, 0.1), d.is_on_floor(), d.motion.mode])
	if prefix == "":
		note("run_ticks", ticks)
	await _stretch(d, prefix + "run", 3.0, func(_t: float) -> void:
		d.input.move = Vector2(0.0, 1.0)
		d.input.sprint = true
		d.input.look_yaw = PI)
	d.input.clear()
	d.input.flap = true
	d.input.move = Vector2(0.0, 1.0)
	d.input.look_yaw = PI
	await wait_seconds(2.0)
	await _stretch(d, prefix + "fly", 3.0, func(_t: float) -> void:
		d.input.flap = true
		d.input.move = Vector2(0.0, 1.0)
		d.input.look_yaw = PI)
	await _stretch(d, prefix + "fly_turn", 3.0, func(t: float) -> void:
		d.input.flap = true
		d.input.move = Vector2(0.0, 1.0)
		d.input.look_yaw = wrapf(PI + t * 0.4, -PI, PI))
	d.input.clear()


func _stretch(d: Dragon, label: String, seconds: float, steer: Callable) -> void:
	var cam := main().dragon_camera
	var speeds := PackedFloat32Array()
	var frames := PackedFloat32Array()
	var view_jumps := PackedFloat32Array()
	var last_p := Vector3.INF
	var last_v := Vector3.INF
	var last_step := Vector3.INF
	var t := 0.0
	var long := []
	var compiles := 0
	_last_pipes = _pipelines()
	PerfStats.frame_parts()
	var last := Time.get_ticks_usec()
	while t < seconds:
		steer.call(t)
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1000000.0
		last = now
		t += dt
		var parts := PerfStats.frame_parts()
		var pipes := _pipelines()
		var new_pipes := pipes - _last_pipes
		_last_pipes = pipes
		if new_pipes > 0:
			compiles += new_pipes
		if dt > 0.025:
			var keys := parts.keys()
			keys.sort_custom(func(a: StringName, b: StringName) -> bool: return int(parts[a]) > int(parts[b]))
			long.append({"t": snappedf(t, 0.01), "ms": snappedf(dt * 1000.0, 0.1),
					"parts": keys.slice(0, 4).map(func(k: StringName) -> String: return "%s %.1f" % [k, int(parts[k]) / 1000.0]),
					"mode": d.motion.mode, "flap": d.motion.flapping, "pipelines": new_pipes})
		var p := d.get_global_transform_interpolated().origin
		if d.model != null:
			# The drawn body: the pivot the animator moves (bob, sway) on
			# the interpolated dragon.
			p = d.get_global_transform_interpolated() * (d.model.transform * d.model.pivot.position)
		var v := cam.global_transform.affine_inverse() * p if cam != null else p
		if last_p != Vector3.INF and dt > 0.0:
			speeds.append(p.distance_to(last_p) / dt)
			frames.append(dt * 1000.0)
			# Where the dragon sits in the view: its frame-to-frame step
			# should change smoothly (the camera eases after it).
			var step := (v - last_v) / dt
			if last_step != Vector3.INF:
				view_jumps.append((step - last_step).length())
			last_step = step
		last_p = p
		last_v = v
	var sorted := speeds.duplicate()
	sorted.sort()
	var median: float = sorted[sorted.size() / 2] if sorted.size() > 0 else 0.0
	# Each frame against the median of the frames round it, so speeding up
	# or slowing down is not counted, only a frame out of step.
	var uneven := 0
	for i in speeds.size():
		var near := speeds.slice(maxi(i - 4, 0), mini(i + 5, speeds.size()))
		near.sort()
		var local: float = near[near.size() / 2]
		if local > 1.0 and absf(speeds[i] - local) > local * SPEED_SLACK:
			uneven += 1
	var fs := frames.duplicate()
	fs.sort()
	var frame_median: float = fs[fs.size() / 2] if fs.size() > 0 else 0.0
	var missed := 0
	for f in frames:
		if f > frame_median * 1.6:
			missed += 1
	var vj := view_jumps.duplicate()
	vj.sort()
	var share := float(uneven) / maxf(speeds.size(), 1.0)
	note(label + "_long", long)
	note(label + "_pipeline_compiles", compiles)
	note(label, {"frames": frames.size(), "frame_median_ms": snappedf(frame_median, 0.01),
			"frame_worst_ms": snappedf(fs[-1] if fs.size() > 0 else 0.0, 0.1), "missed": missed,
			"speed_median": snappedf(median, 0.01), "uneven": uneven, "uneven_share": snappedf(share, 0.001),
			"view_jump_p50": snappedf(vj[vj.size() / 2] if vj.size() > 0 else 0.0, 0.1),
			"view_jump_p95": snappedf(vj[int(vj.size() * 0.95)] if vj.size() > 0 else 0.0, 0.1),
			"speed_sample": Array(speeds.slice(20, 50)).map(func(x: float) -> float: return snappedf(x, 0.1))})
	if not is_headless():
		check(share <= MAX_UNEVEN, "%s: the drawn dragon moves evenly frame to frame (%d of %d frames off by over %d%%)"
				% [label, uneven, speeds.size(), int(SPEED_SLACK * 100.0)])


var _last_pipes := 0


## Render pipelines compiled so far (every kind Godot counts).
static func _pipelines() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)
			+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
			+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))

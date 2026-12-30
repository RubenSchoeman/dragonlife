extends Scenario
## Phase 1: performance. Flies at 40 m/s over the world and checks the frame
## time against the budget in docs/DECISIONS.md. Frame times only mean
## something with a real renderer (tools/screenshot.sh flythrough); headless
## it only checks that terrain keeps loading under a fast-moving viewer.
const TAGS := ["visual", "world"]

const SPEED := 40.0
const BUDGET_AVG_MS := 8.0
const BUDGET_P99_MS := 16.6


func timeout_seconds() -> float:
	return 180.0


func run() -> void:
	var w := world()
	var cam := camera()
	var seconds := 15.0 if is_headless() else 60.0
	if not is_headless():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	# `--noflora` measures terrain, water and sky alone.
	if Cmdline.user_args().has("noflora") and w.flora_layer != null:
		w.flora_layer.queue_free()
		w.flora_layer = null
	# `--nocollision`: no terrain collision built (to measure what it costs).
	if Cmdline.user_args().has("nocollision"):
		w.terrain.generate_collisions = false
	DebugConsole.execute("time 10")
	check(not is_nan(await wait_for_ground(cam.position.x, cam.position.z)), "Terrain should load at the start")
	await wait_seconds(8.0)  # let the far terrain and flora settle first

	var frames := PackedFloat32Array()
	## Slow frames (over 8 ms): what the game's parts and the engine spent.
	var slow: Array[Dictionary] = []
	PerfStats.reset()
	var start := cam.position
	var elapsed := 0.0
	var last := Time.get_ticks_usec()
	while elapsed < seconds:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1000000.0
		last = now
		elapsed += dt
		frames.append(dt * 1000.0)
		var parts := PerfStats.frame_parts()
		if dt * 1000.0 > 8.0 and slow.size() < 40:
			var top := ""
			var top_us := 0
			for part: StringName in parts:
				if int(parts[part]) > top_us:
					top_us = int(parts[part])
					top = part
			slow.append({"ms": snappedf(dt * 1000.0, 0.1), "top_part": top, "top_part_ms": snappedf(top_us / 1000.0, 0.01),
					"process_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01),
					"physics_ms": snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.01),
					"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)})
		# A gently curving path that follows the land about 50 m up.
		var heading := 0.7 + 0.5 * sin(elapsed * 0.07)
		var dir := Vector3(cos(heading), 0.0, sin(heading))
		var pos := cam.position + dir * SPEED * dt
		var target_y := maxf(w.shape.height_at(pos.x + dir.x * 80.0, pos.z + dir.z * 80.0), 0.0) + 50.0
		pos.y = lerpf(pos.y, target_y, minf(dt * 0.8, 1.0))
		cam.position = pos
		cam.aim_at(pos + dir * 100.0 + Vector3(0.0, -18.0, 0.0))

	note("distance_m", snappedf(cam.position.distance_to(start), 1.0))
	note("frames", frames.size())
	var sorted := frames.duplicate()
	sorted.sort()
	var total := 0.0
	var over_budget := 0
	var over_8 := 0
	for ms in frames:
		total += ms
		if ms > 16.6:
			over_budget += 1
		if ms > 8.0:
			over_8 += 1
	var avg := total / frames.size()
	var p99 := sorted[int(sorted.size() * 0.99)]
	note("avg_ms", snappedf(avg, 0.01))
	note("p99_ms", snappedf(p99, 0.01))
	note("worst_ms", snappedf(sorted[-1], 0.01))
	note("frames_over_16_6_ms", over_budget)
	note("frames_over_8_ms", over_8)
	note("mesh_blocks", w.terrain.debug_get_mesh_block_count())
	note("slow_frames", slow)
	note("parts", PerfStats.report())
	if w.flora_layer != null:
		note("plants_shown", w.flora_layer.plant_count())

	if not is_headless():
		check(avg < BUDGET_AVG_MS, "Average frame time %.2f ms should be under %.1f ms" % [avg, BUDGET_AVG_MS])
		check(p99 < BUDGET_P99_MS, "99%% of frames should be under %.1f ms (got %.2f ms)" % [BUDGET_P99_MS, p99])
	await screenshot("end")
	# Terrain must have kept up with the viewer (matters for the server too).
	var t0 := Time.get_ticks_msec()
	var ground := await wait_for_ground(cam.position.x, cam.position.z, 5.0)
	check(not is_nan(ground), "Full-detail ground should be loaded under the viewer within 5 s of stopping")
	note("ground_wait_ms", Time.get_ticks_msec() - t0)

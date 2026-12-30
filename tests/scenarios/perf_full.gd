extends Scenario
## Phase 13 task 5: the performance pass's full scene. A juvenile (so the
## mother comes) with animals, wild dragons, sound, ambience and music on,
## measured in two stretches: at the nest (the mother, a herd of deer, the
## nest's eggs-and-young machinery) and flying past a wild dragon's lair
## (terrain and flora streaming, the wild dragon in the air). Notes each
## stretch's frame times and where the time went (PerfStats).
##
## Frame times only mean something with a real renderer
## (`tools/screenshot.sh perf_full`), where they are held to the budgets in
## docs/DECISIONS.md; headless it checks the server's own parts against
## theirs (the game logic must leave the frame to drawing).
const TAGS := ["visual", "world"]
## tools/check.sh runs it on its own: its CPU budgets mean nothing beside other games.
const ALONE := true

const START_STAGE := &"juvenile"
const BUDGET_AVG_MS := 8.0
const BUDGET_P99_MS := 16.6
## Game logic (everything PerfStats measures, server and client parts) per
## second of play, headless: 1000 ms/s is a whole core.
const BUDGET_LOGIC_MS_PER_S := 120.0
## The server's tick (the session's part) per second.
const BUDGET_SERVER_MS_PER_S := 60.0
## A frame this long or 2.5 × the median, whichever is more, is a hitch.
const HITCH_MIN_MS := 12.0
const NEST_SECONDS := 20.0
const FLIGHT_SECONDS := 30.0
const SETTLE_SECONDS := 8.0


func timeout_seconds() -> float:
	return 240.0


func wants_fauna() -> bool:
	return true


func wants_mother() -> bool:
	return true


func wants_wild() -> bool:
	return true


func run() -> void:
	var d := dragon()
	var s := main().session
	if not is_headless():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	DebugConsole.execute("time 10")
	DebugConsole.execute("creative on")  # nothing may end the run early
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	main().ensure_ambience()
	main().ensure_music()
	DebugConsole.execute("music play")
	DebugConsole.execute("spawn deer 8 25")
	DebugConsole.execute("spawn rabbit 5 15")
	await wait_seconds(SETTLE_SECONDS)

	# 1. At the nest.
	var nest := await _measure("nest", NEST_SECONDS, func(_t: float) -> void: pass)
	note("nest_animals", s.fauna.sim.creatures.size())
	note("nest_npc_dragons", s.npcs.size())
	check(s.mothers.mother_of(d.species.id) != null, "The mother should be about during the nest stretch")
	check(s.fauna.sim.creatures.size() >= 10, "Animals should be about (got %d)" % s.fauna.sim.creatures.size())
	await screenshot("nest")

	# 2. Flying past a wild dragon's lair: start 500 m out, fly past it.
	var t := s.wild.map().nearest(d.global_position)
	check(t != null, "A wild dragon's territory lies within 4 km")
	if t == null:
		return
	var start := t.lair + Vector3(-450.0, 0.0, -300.0)
	start.y = maxf(world().shape.height_at(start.x, start.z), TerrainShape.SEA_LEVEL) + 40.0
	main().teleport_subject(start)
	var heading := atan2(-(t.lair.x - start.x), -(t.lair.z - start.z))
	d.input.look_yaw = heading
	main().dragon_camera.yaw = heading
	d.input.move = Vector2(0.0, 1.0)
	d.input.flap = true
	await wait_seconds(SETTLE_SECONDS)
	var steer := func(_t: float) -> void:
		# Flap below 45 m over the ground, glide above it.
		var ground := maxf(world().shape.height_at(d.global_position.x, d.global_position.z), TerrainShape.SEA_LEVEL)
		d.input.flap = d.global_position.y - ground < 45.0
		d.input.move = Vector2(0.0, 1.0)
	var flight := await _measure("flight", FLIGHT_SECONDS, steer)
	note("flight_npc_dragons", s.npcs.size())
	note("flight_wild", s.wild.wild.size())
	note("flight_distance_m", snappedf(Territories.flat(d.global_position, start), 1.0))
	check(s.wild.wild.size() >= 1, "A wild dragon should be about during the flight")
	check(Territories.flat(d.global_position, start) > 300.0, "The dragon should have flown far (%.0f m)" % Territories.flat(d.global_position, start))
	await screenshot("flight")
	d.input.clear()

	for stretch: Dictionary in [nest, flight]:
		var label: String = stretch["label"]
		if is_headless():
			check(stretch["logic_ms_per_s"] < BUDGET_LOGIC_MS_PER_S,
					"%s: game logic should take under %.0f ms per second (got %.1f)" % [label, BUDGET_LOGIC_MS_PER_S, stretch["logic_ms_per_s"]])
			check(stretch["server_ms_per_s"] < BUDGET_SERVER_MS_PER_S,
					"%s: the server's tick should take under %.0f ms per second (got %.1f)" % [label, BUDGET_SERVER_MS_PER_S, stretch["server_ms_per_s"]])
		else:
			check(stretch["avg_ms"] < BUDGET_AVG_MS, "%s: average frame %.2f ms should be under %.1f ms" % [label, stretch["avg_ms"], BUDGET_AVG_MS])
			check(stretch["p99_ms"] < BUDGET_P99_MS, "%s: 99%% of frames should be under %.1f ms (got %.2f)" % [label, BUDGET_P99_MS, stretch["p99_ms"]])


## Runs `steer` every frame for `seconds`, noting frame times and the parts'
## loads under `<label>_…`. Returns the summary.
func _measure(label: String, seconds: float, steer: Callable) -> Dictionary:
	PerfStats.reset()
	PerfStats.frame_parts()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	note("voxel_stats_keys", world().terrain.get_statistics())
	var frames := PackedFloat32Array()
	var frame_parts: Array[Dictionary] = []
	var elapsed := 0.0
	var last := Time.get_ticks_usec()
	while elapsed < seconds:
		steer.call(elapsed)
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1000000.0
		last = now
		elapsed += dt
		frames.append(dt * 1000.0)
		var fp := PerfStats.frame_parts()
		fp[&"~process"] = int(Performance.get_monitor(Performance.TIME_PROCESS) * 1000000.0)
		fp[&"~physics"] = int(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000000.0)
		fp[&"~cpu_render"] = int(RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()) * 1000.0)
		fp[&"~gpu_render"] = int(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()) * 1000.0)
		var vs: Dictionary = world().terrain.get_statistics()
		for k: String in vs:
			if k.begins_with("time_"):
				fp[StringName("~v_" + k.trim_prefix("time_"))] = int(vs[k])
		frame_parts.append(fp)
	var span := PerfStats.seconds()
	var parts := PerfStats.report(span)
	var sorted := frames.duplicate()
	sorted.sort()
	var total := 0.0
	for ms in frames:
		total += ms
	var logic := 0.0
	for part: String in parts:
		# The session's laps are inside it; later_* is drawing (the HUD).
		if part != "session" and not part.begins_with("later_"):
			logic += float(parts[part]["ms_per_s"])
	var out := {
		"label": label,
		"frames": frames.size(),
		"avg_ms": snappedf(total / frames.size(), 0.01),
		"p99_ms": snappedf(sorted[int(sorted.size() * 0.99)], 0.01),
		"worst_ms": snappedf(sorted[-1], 0.01),
		"logic_ms_per_s": snappedf(logic, 0.01),
		"server_ms_per_s": float(parts.get("session", {}).get("ms_per_s", 0.0)),
	}
	# Hitches (owner play-test 2026-12-29: "a lot of stuttering"): frames
	# far over the usual one, with the parts that took longest in each.
	var median: float = sorted[sorted.size() / 2]
	var hitch_ms := maxf(median * 2.5, HITCH_MIN_MS)
	var hitches := []
	for i in frames.size():
		if frames[i] < hitch_ms:
			continue
		var top := []
		var fp: Dictionary = frame_parts[i]
		var keys := fp.keys()
		keys.sort_custom(func(a: StringName, b: StringName) -> bool: return int(fp[a]) > int(fp[b]))
		for k: StringName in keys.slice(0, 7):
			top.append("%s %.1f" % [k, int(fp[k]) / 1000.0])
		hitches.append({"ms": snappedf(frames[i], 0.1), "at_s": snappedf(_sum_to(frames, i) / 1000.0, 0.01), "parts": top})
	out["hitches"] = hitches.size()
	out["hitches_per_min"] = snappedf(hitches.size() / maxf(elapsed / 60.0, 0.01), 0.1)
	note("%s_hitch_list" % label, hitches.slice(0, 25))
	for key: String in out:
		if key != "label":
			note("%s_%s" % [label, key], out[key])
	note("%s_parts" % label, parts)
	note("%s_draw_calls" % label, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	note("%s_primitives" % label, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	print("[perf] %s: avg %.2f ms, p99 %.2f ms, worst %.2f ms\n%s" % [label, out["avg_ms"], out["p99_ms"], out["worst_ms"], PerfStats.describe(span)])
	return out


static func _sum_to(frames: PackedFloat32Array, i: int) -> float:
	var t := 0.0
	for k in i:
		t += frames[k]
	return t

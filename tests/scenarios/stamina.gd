extends Scenario
## Phase 5: flapping and running cost stamina. The dragon flaps until it is
## exhausted, cannot climb any more, glides down, rests, and can fly again.
## Exhausted dragons cannot run; digging needs stamina.
const TAGS := ["smoke"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 150.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var v := d.vitals
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	var start := d.global_position
	var inland := world().shape.find_land(Vector2(start.x, start.z) + Vector2(300.0, 300.0))
	var heading := atan2(-(inland.x - start.x), -(inland.y - start.z))
	d.input.look_yaw = heading
	main().dragon_camera.yaw = heading

	# Sprint-flap until exhausted.
	d.input.flap = true
	d.input.move = Vector2(0.0, 1.0)
	d.input.sprint = true
	var t0 := game_msec()
	var flying_ok := false
	while not v.exhausted and game_msec() - t0 < 20000:
		await get_tree().physics_frame
		flying_ok = flying_ok or d.motion.mode == DragonMode.AIR
	var seconds := (game_msec() - t0) / 1000.0
	note("seconds_to_exhaustion", seconds)
	note("height_at_exhaustion", d.global_position.y - start.y)
	check(flying_ok, "The dragon should take off")
	check(v.exhausted, "Sprint-flapping should exhaust the dragon")
	check(seconds > 4.0 and seconds < 12.0, "Exhaustion should take several seconds of sprint-flapping (%.1f s)" % seconds)
	await screenshot("exhausted")

	# Still holding flap: no wing beats, it sinks.
	await wait_seconds(1.0)
	check(not d.motion.flap_allowed and not d.motion.flapping, "An exhausted dragon cannot flap")
	check(d.motion.velocity.y < 0.0, "An exhausted dragon sinks even with flap held (%.1f m/s)" % d.motion.velocity.y)
	check(d.motion.horizontal_speed() < d.def.flap_sprint_speed - 1.0, "...and cannot sprint-fly")
	var gliding_stamina := v.stamina.value
	await wait_seconds(2.0)
	check(v.stamina.value > gliding_stamina, "Gliding should recover stamina slowly")

	# Land by braking, rest, fly again.
	d.input.flap = false
	d.input.sprint = false
	d.input.move = Vector2(0.0, -1.0)
	check(await wait_for_landing(60.0), "The exhausted dragon should glide down and land")
	d.input.move = Vector2.ZERO
	t0 = game_msec()
	while v.exhausted and game_msec() - t0 < 10000:
		await get_tree().physics_frame
	note("seconds_to_recover", (game_msec() - t0) / 1000.0)
	check(not v.exhausted, "Resting should end exhaustion within a few seconds")
	d.input.flap = true
	await wait_seconds(1.0)
	check(d.motion.mode == DragonMode.AIR and d.motion.flapping, "A rested dragon can fly again")
	d.input.flap = false
	d.input.move = Vector2(0.0, -1.0)
	check(await wait_for_landing(30.0), "...and land")
	d.input.move = Vector2.ZERO

	# Plain flapping drains at the flap rate.
	DebugConsole.execute("setvital stamina 100")
	d.input.flap = true
	await wait_seconds(3.0)
	d.input.flap = false
	note("stamina_after_3s_flap", v.stamina.value)
	check(absf((100.0 - v.stamina.value) - d.def.flap_stamina * 3.0) < d.def.flap_stamina * 0.6,
			"Three seconds of flapping should cost about %.0f stamina (cost %.1f)" % [d.def.flap_stamina * 3.0, 100.0 - v.stamina.value])
	d.input.move = Vector2(0.0, -1.0)
	check(await wait_for_landing(30.0), "The dragon should land again")

	# No running while exhausted (facing where it goes, so it does not slow
	# down to turn).
	var flat := _flattest_heading(d.global_position)
	d.input.look_yaw = flat
	d.motion.yaw = flat
	d.rotation.y = flat
	DebugConsole.execute("setvital stamina 0")
	d.input.move = Vector2(0.0, 1.0)
	d.input.sprint = true
	var tired_speed := await _speed_after(1.5)
	DebugConsole.execute("setvital stamina 100")
	var rested_speed := await _speed_after(1.5)
	note("exhausted_run_speed", tired_speed)
	note("run_speed", rested_speed)
	check(tired_speed <= d.def.walk_speed * 1.2, "An exhausted dragon only walks (%.1f m/s)" % tired_speed)
	check(rested_speed > tired_speed + 3.0, "A rested dragon runs (%.1f m/s)" % rested_speed)
	check(v.stamina.value < 100.0, "Running costs stamina")
	d.input.clear()
	await wait_seconds(1.0)

	# Digging needs stamina.
	DebugConsole.execute("setvital stamina 1")
	var below := d.chest() + Vector3.DOWN * 3.0
	var refusal := session.try_dig(multiplayer.get_unique_id(), below)
	note("tired_dig", refusal)
	check(refusal == "too tired", "A bite with no stamina left should be refused (%s)" % refusal)
	DebugConsole.execute("setvital stamina 50")
	check(session.try_dig(multiplayer.get_unique_id(), below) == "", "A rested dragon can bite")
	check(v.stamina.value < 50.0 - d.def.dig_stamina * 0.9, "A bite costs stamina (%.1f)" % v.stamina.value)


## Average horizontal speed over the last half of `seconds`.
func _speed_after(seconds: float) -> float:
	var ticks := roundi(seconds * 0.5 * Engine.physics_ticks_per_second)
	await wait_physics_frames(ticks)
	var p := main().dragon.global_position
	await wait_physics_frames(ticks)
	var q := main().dragon.global_position
	return Vector2(q.x - p.x, q.z - p.z).length() * Engine.physics_ticks_per_second / ticks


## The heading (yaw) along which the ground is most level for 20 m.
func _flattest_heading(p: Vector3) -> float:
	var best := 0.0
	var best_rise := INF
	for i in 16:
		var yaw := TAU * i / 16.0
		var dir := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var rise := 0.0
		var h := world().shape.height_at(p.x, p.z)
		for k in range(1, 5):
			var q := p + dir * 5.0 * k
			var hq := world().shape.height_at(q.x, q.z)
			rise += absf(hq - h)
			h = hq
		if world().shape.water_depth_at(p.x + dir.x * 20.0, p.z + dir.z * 20.0) <= 0.0 and rise < best_rise:
			best_rise = rise
			best = yaw
	return best

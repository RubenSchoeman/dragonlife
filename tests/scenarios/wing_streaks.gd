extends Scenario
## Wing streaks and drift (owner request, 2026-11-16): fast flight (a stoop)
## and a tight banked turn trail thin streaks from both wing tips; a plain
## glide does not. In a banked turn the flight path lags the heading (the
## body slides wide) and catches up after. Screenshots: stoop, turn.
## Headless there is no model: only the drift is checked (the streaks need
## tools/screenshot.sh wing_streaks).
const TAGS := ["visual"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 90.0


func run() -> void:
	var d := dragon()
	DebugConsole.execute("time 10")
	DebugConsole.execute("grow adult")
	check(await wait_for_landing(60.0), "The dragon lands")
	await wait_physics_frames(10)
	var streaks: WingStreaks = d.model.streaks if d.model != null else null
	note("drawn", streaks != null)
	if streaks != null:
		check(streaks.point_count() == 0, "No streaks standing on the ground")

	# Climb high, then glide level: no streaks.
	DebugConsole.execute("setvital stamina 100")
	d.input.player_flight = true
	d.input.flap = true
	var ground := d.global_position.y
	for i in 6:
		await wait_seconds(4.0)
		DebugConsole.execute("setvital stamina 100")
	note("climbed_m", d.global_position.y - ground)
	d.input.move = Vector2(0.0, 1.0)
	await wait_seconds(4.0)
	d.input.flap = false
	d.input.move = Vector2.ZERO
	await wait_seconds(3.0)
	if streaks != null:
		note("glide_points", streaks.point_count())
		check(streaks.point_count() == 0, "A plain glide trails no streaks (%d points)" % streaks.point_count())

	# A full banked turn: streaks, and the path lags the heading.
	d.input.move = Vector2(-1.0, 0.0)
	await wait_seconds(1.5)
	var travel := Vector3(d.motion.velocity.x, 0.0, d.motion.velocity.z).normalized()
	var lag := travel.signed_angle_to(d.motion.forward(), Vector3.UP)
	note("turn_drift_rad", lag)
	note("turn_roll", d.motion.roll)
	note("turn_rate", d.motion.turn_rate)
	note("turn_speed", Vector2(d.motion.horizontal_speed(), d.motion.velocity.y).length())
	note("turn_load_g", absf(d.motion.turn_rate) * Vector2(d.motion.horizontal_speed(), d.motion.velocity.y).length() / d.def.gravity)
	check(lag > 0.05, "In a banked turn the path lags the heading (drift %.2f rad)" % lag)
	if streaks != null:
		note("turn_strength", streaks.strength())
		check(streaks.point_count() > 4, "A tight turn trails streaks (%d points)" % streaks.point_count())
		await screenshot("turn")
	d.input.move = Vector2.ZERO
	await wait_seconds(2.5)
	travel = Vector3(d.motion.velocity.x, 0.0, d.motion.velocity.z).normalized()
	lag = travel.signed_angle_to(d.motion.forward(), Vector3.UP)
	check(absf(lag) < 0.02, "Level again, the path catches up (%.3f rad)" % lag)
	if streaks != null:
		check(streaks.point_count() == 0, "and the streaks fade (%d points)" % streaks.point_count())

	# A stoop: fast, streaks.
	d.input.tuck = true
	d.input.move = Vector2(0.0, 1.0)
	d.input.look_pitch = -1.0
	var fast := false
	for i in 300:
		await wait_physics_frames(1)
		if Vector2(d.motion.horizontal_speed(), d.motion.velocity.y).length() > d.def.glide_speed * StreakRules.speed_full:
			fast = true
			break
	await wait_physics_frames(10)
	note("stoop_mode", DragonMode.NAMES[d.motion.mode])
	note("stoop_speed", Vector2(d.motion.horizontal_speed(), d.motion.velocity.y).length())
	check(fast, "The stoop gets fast")
	if streaks != null:
		note("stoop_strength", streaks.strength())
		check(streaks.strength() > 0.8 and streaks.point_count() > 4, "A fast stoop trails full streaks (%.2f, %d points)" % [streaks.strength(), streaks.point_count()])
		await screenshot("stoop")
	d.input.clear()

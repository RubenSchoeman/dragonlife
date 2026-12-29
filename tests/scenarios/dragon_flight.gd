extends Scenario
## Phase 2: flying. A scripted dragon takes off straight up, flies forward,
## glides when the flap key is released, dives, and comes back down to land.
const TAGS := ["smoke"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 170.0


func run() -> void:
	var d := dragon()
	var w := world()
	var cam := main().dragon_camera
	DebugConsole.execute("time 10")
	check(await wait_for_landing(), "The dragon should land on its feet after spawning")
	await wait_physics_frames(20)
	var start := d.global_position
	# Fly inland so the flight ends over land.
	var inland := w.shape.find_land(Vector2(start.x, start.z) + Vector2(300.0, 300.0))
	var heading := atan2(-(inland.x - start.x), -(inland.y - start.z))
	d.input.look_yaw = heading
	cam.yaw = heading

	# Not allowed to flap (no stamina): the key does nothing.
	DebugConsole.execute("setvital stamina 0")
	d.input.flap = true
	await wait_physics_frames(60)
	check(d.motion.mode == DragonMode.GROUND, "Without permission to flap the dragon should stay on the ground")
	DebugConsole.execute("setvital stamina 100")

	# Hold flap: straight up.
	await wait_physics_frames(180)
	var top := d.global_position
	note("climb_3s_m", top.y - start.y)
	check(d.motion.mode == DragonMode.AIR, "Holding flap should take off")
	check(top.y - start.y > 12.0, "3 s of flapping should climb well over 12 m (got %.1f)" % (top.y - start.y))
	check(Vector2(top.x - start.x, top.z - start.z).length() < 3.0, "Flapping without a direction should go straight up")
	check(d.motion.flapping, "The motion should report flapping (stamina hook)")
	await screenshot("takeoff")

	# Flap forward.
	d.input.move = Vector2(0.0, 1.0)
	await wait_physics_frames(480)
	note("flap_speed", d.motion.horizontal_speed())
	check(absf(d.motion.horizontal_speed() - d.def.flap_speed) < 1.0, "Flapping forward should reach flap speed (got %.1f)" % d.motion.horizontal_speed())
	check(d.global_position.y > top.y + 15.0, "Flapping forward should keep climbing")
	check(absf(angle_difference(d.motion.yaw, heading)) < 0.05, "It should fly where the camera looks")
	await screenshot("flap")

	# Release everything: glide.
	d.input.clear()
	await wait_physics_frames(180)
	var glide_from := d.global_position
	await wait_physics_frames(180)
	var glide := d.global_position - glide_from
	var glide_ratio := Vector2(glide.x, glide.z).length() / maxf(-glide.y, 0.01)
	note("glide_ratio", glide_ratio)
	note("glide_speed", d.motion.horizontal_speed())
	check(d.motion.mode == DragonMode.AIR and not d.motion.flapping, "Releasing flap should glide")
	check(glide.y < -3.0 and glide.y > -12.0, "A glide should sink slowly (%.1f m in 3 s)" % glide.y)
	check(glide_ratio > 5.0, "A glide should go far for the height it loses (ratio %.1f)" % glide_ratio)
	await screenshot("glide")

	# Turn left while gliding: the look direction leads, the dragon follows.
	d.input.look_yaw = heading + PI * 0.5
	cam.yaw = d.input.look_yaw
	d.input.move = Vector2(0.0, 1.0)
	await wait_physics_frames(45)
	await screenshot("turn")
	await wait_physics_frames(75)
	check(absf(angle_difference(d.motion.yaw, heading + PI * 0.5)) < 0.1, "It should turn to the new look direction in the air")
	d.input.move = Vector2.ZERO

	# Dive, then pull out the way a player does: W held, looking up (the
	# player's flight controls; play-test 2026-11-16: a glide pays for every
	# climb with speed, so a dive is what buys the climb).
	d.input.descend = true
	await wait_physics_frames(150)
	note("dive_sink", -d.motion.velocity.y)
	check(d.motion.velocity.y < -12.0, "Diving should drop fast (got %.1f m/s)" % d.motion.velocity.y)
	await screenshot("dive")
	d.input.descend = false
	d.input.player_flight = true
	d.input.move = Vector2(0.0, 1.0)
	d.input.look_yaw = d.motion.yaw
	d.input.look_pitch = 0.6
	await wait_physics_frames(60)
	note("height_above_ground_after_dive", d.global_position.y - w.shape.height_at(d.global_position.x, d.global_position.z))
	check(d.motion.velocity.y > 0.0, "Pulling out of a dive should swoop upward (got %.1f m/s)" % d.motion.velocity.y)
	d.input.player_flight = false
	d.input.look_pitch = 0.0
	d.input.move = Vector2.ZERO

	# Brake down to a landing, circling so it stays over the same land.
	var landed := false
	for i in 60 * 90:
		d.input.look_yaw = d.motion.yaw
		d.input.move = Vector2(-0.6, -1.0)
		await get_tree().physics_frame
		if d.is_grounded():
			landed = true
			break
	d.input.clear()
	check(landed, "The dragon should land when it reaches the ground")
	await wait_physics_frames(90)
	var here := d.global_position
	note("landed_at", [here.x, here.y, here.z])
	check(d.motion.mode == DragonMode.GROUND, "It should be in ground mode after landing")
	check(absf(here.y - w.loaded_ground_height(here.x, here.z)) < 0.6, "It should stand on the ground after landing")
	check(d.motion.horizontal_speed() < 0.1, "It should come to a stop after landing")
	await screenshot("landed")

	# Fast flight: terrain must load ahead quickly enough that the dragon
	# never has to wait for it.
	var waited_before := d.waiting_ticks
	# Head where the ground ahead stays lowest: where the dragon landed
	# depends on the flight before (drift), and a mountain in the way
	# would stop it.
	d.input.look_yaw = clear_heading(w, here)
	cam.yaw = d.input.look_yaw
	d.input.flap = true
	d.input.move = Vector2(0.0, 1.0)
	d.input.sprint = true
	# Stamina kept up: a tired dragon would drop.
	for k in 20:
		DebugConsole.execute("setvital stamina 100")
		await wait_physics_frames(60)
	note("fast_flight_speed", d.motion.horizontal_speed())
	note("fast_flight_waiting_ticks", d.waiting_ticks - waited_before)
	note("fast_flight_m", here.distance_to(d.global_position))
	note("fast_flight_lowest_stamina", d.vitals.stamina.value)
	check(absf(d.motion.horizontal_speed() - d.def.flap_sprint_speed) < 1.0, "Sprint-flapping should reach the fast flap speed")
	check(d.waiting_ticks - waited_before < 30, "Fast flight should not stall waiting for terrain (%d ticks)" % (d.waiting_ticks - waited_before))
	check(here.distance_to(d.global_position) > 300.0, "20 s of fast flight should cover a long way")


## Heading (yaw) from `from` whose highest ground over the next 500 m is lowest.
func clear_heading(w: World, from: Vector3) -> float:
	var best := 0.0
	var best_top := INF
	for i in 16:
		var yaw := TAU * i / 16.0
		var dir := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var top := -INF
		for k in range(1, 21):
			var p := from + dir * 25.0 * k
			top = maxf(top, w.shape.height_at(p.x, p.z))
		if top < best_top:
			best_top = top
			best = yaw
	return best

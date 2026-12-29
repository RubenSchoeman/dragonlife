extends Scenario
## Phase 7: the ability key (Q). Fire breath drains the ability bar while
## held (about 8 s from full), stops when the bar is empty (a press then
## only fizzles), and the bar trickles back by itself; creative costs
## nothing. Rock spit (earth): one shot per press with a cooldown, six from
## a full bar, flying an arc to the ground. With a renderer: a picture of
## each breath and a rock in flight.
const TAGS := ["smoke"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var player: NetPlayer = session.players[multiplayer.get_unique_id()]
	var v := d.vitals
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	check(d.ability != null and d.ability.id == &"fire_breath", "A fire dragon breathes fire")
	check(DebugConsole.execute("abilities").contains("rock_spit"), "abilities lists them all")

	d.input.look_yaw = d.motion.yaw
	# Breathe for two seconds.
	var start := v.energy.value
	d.input.ability = true
	await wait_seconds(2.0)
	check(d.breathing, "Holding Q breathes")
	check(DragonState.capture(d).breathing, "and tells the others")
	d.input.ability = false
	await wait_physics_frames(2)
	check(not d.breathing, "Letting go stops it")
	var used := start - v.energy.value
	note("energy_used_2s", used)
	check(absf(used - 2.0 * d.ability.energy_per_second) < 3.0, "Two seconds cost about %.0f (%.1f)" % [2.0 * d.ability.energy_per_second, used])
	check(absf(player.breath_seconds - 2.0) < 0.2, "The server counted the breath (%.2f s)" % player.breath_seconds)

	# Until the bar is empty.
	DebugConsole.execute("setvital energy 3")
	d.input.ability = true
	await wait_seconds(0.6)
	check(v.energy.value < AbilityRules.BREATH_MIN + 0.1, "The breath empties the bar (%.2f)" % v.energy.value)
	check(not d.breathing, "and stops when it is empty")
	d.input.ability = false
	DebugConsole.execute("setvital energy 0")
	await wait_physics_frames(2)
	var fizzles := d.fizzles
	d.input.ability = true
	await wait_physics_frames(3)
	check(d.fizzles == fizzles + 1 and not d.breathing, "Pressing with an empty bar only fizzles")
	d.input.ability = false
	d.input.ability = true
	await wait_seconds(5.0)
	check(not d.breathing, "Holding on does not breathe the trickle away")
	d.input.ability = false
	note("energy_after_5s_empty", v.energy.value)
	check(v.energy.value > 0.5 and v.energy.value < 1.5, "The bar trickles back (0.2/s): %.2f" % v.energy.value)

	# Creative: free.
	DebugConsole.execute("creative on")
	DebugConsole.execute("setvital energy 50")
	d.input.ability = true
	await wait_seconds(1.0)
	d.input.ability = false
	check(v.energy.value >= 50.0, "Creative breath is free (%.1f)" % v.energy.value)
	DebugConsole.execute("creative off")

	# Rock spit.
	check(DebugConsole.execute("ability rock_spit").contains("rock_spit"), "ability rock_spit switches the ability")
	v.energy.fill()
	d.input.look_yaw = d.motion.yaw
	# The crosshair on the sky (0.6 rad up): the rock goes toward the far
	# point along it (AimRules), not into the rise ahead.
	d.input.look_pitch = 0.6 - DragonCamera.REST_PITCH
	note("mouth_height_above_ground", AbilityRules.mouth(d.def, d.global_position, d.motion.yaw).y - world().shape.height_at(d.global_position.x, d.global_position.z))
	await _press(d)
	check(player.last_shot == "shot", "Q shoots a rock (%s)" % player.last_shot)
	check(absf(v.energy.value - (v.energy.max_value - d.ability.energy_per_use)) < 0.5, "A shot costs %.0f (%.1f left)" % [d.ability.energy_per_use, v.energy.value])
	check(session.abilities.projectiles.size() == 1, "A rock is in flight")
	await _press(d)
	check(player.last_shot == "too fast", "Shots have a cooldown (%s)" % player.last_shot)
	if not is_headless():
		await wait_physics_frames(12)
		await _look_at_dragon_from_side(d)
		await screenshot("rock_spit")
	var landings := session.abilities.landings
	var waited := 0.0
	while session.abilities.landings == landings and waited < 8.0:
		await wait_physics_frames(6)
		waited += 0.1
	check(session.abilities.landings == landings + 1, "The rock comes down (%.1f s)" % waited)
	var hit := session.abilities.last_landing
	var dist := Vector2(hit.x, hit.z).distance_to(Vector2(d.global_position.x, d.global_position.z))
	note("rock_distance", dist)
	check(dist > 15.0, "It flies a good way (%.0f m)" % dist)
	# It knocked a crater there, so the landing point is now air within it.
	var sdf := world().terrain_sdf(hit)
	check(sdf > -1.0 and sdf < d.ability.crater_radius + 0.5, "and lands on the ground (sdf %.2f in its crater)" % sdf)
	check(session.abilities.projectiles.is_empty(), "and is gone")
	var shots := 1
	for i in 8:
		await wait_seconds(d.ability.cooldown + 0.05)
		await _press(d)
		if player.last_shot != "shot":
			break
		shots += 1
	note("shots_from_full", shots)
	check(shots == 6 and player.last_shot == "no energy", "Six shots from a full bar, then none (%d, %s)" % [shots, player.last_shot])
	var fizzles_now := d.fizzles
	await _press(d)
	check(d.fizzles == fizzles_now + 1, "An empty bar fizzles")

	if not is_headless():
		DebugConsole.execute("creative on")
		d.input.look_pitch = 0.05
		for id in ["fire_breath", "water_jet", "frost_breath"]:
			DebugConsole.execute("ability " + id)
			d.input.ability = true
			await wait_seconds(0.7)
			await _look_at_dragon_from_side(d)
			await screenshot(id)
			d.input.ability = false
			await wait_seconds(0.8)
		DebugConsole.execute("creative off")
	DebugConsole.execute("ability fire_breath")


func _press(d: Dragon) -> void:
	d.input.ability = false
	await wait_physics_frames(2)
	d.input.ability = true
	await wait_physics_frames(2)
	d.input.ability = false


func _look_at_dragon_from_side(d: Dragon) -> void:
	var cam := main().dragon_camera
	cam.yaw = d.motion.yaw + PI * 0.5
	await wait_frames(3)

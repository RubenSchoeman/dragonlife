extends Scenario
## Phase 8 task 1: a dragon's life stage follows its age. A hatchling is
## small, slow, flies only a few seconds and cannot breathe; time (fast-forwarded) makes it a
## juvenile; `grow` jumps stages; a young dragon's body is left at its size.
## Screenshots: one per stage.
const TAGS := ["smoke"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 150.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var player: NetPlayer = session.players[multiplayer.get_unique_id()]
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	check(d.stage.id == &"adult", "New players start as adults until the new-game flow (%s)" % d.stage.id)
	var adult_run := d.def.run_speed
	var adult_length := d.def.body_length

	# Hatchling.
	note("grow_hatchling", DebugConsole.execute("grow hatchling"))
	check(d.stage.id == &"hatchling", "grow hatchling makes a hatchling")
	check(is_equal_approx(d.def.body_length, adult_length * d.stage.size), "A hatchling is small (%.2f m body)" % d.def.body_length)
	check(d.vitals.health.max_value < 50.0, "and has little health (%.0f)" % d.vitals.health.max_value)
	check(d.ability == null, "and no ability")
	check(player.move_check.max_speed < MoveCheck.fastest_speed(d.species), "The server's move check follows the stage")
	var capsule := (d.get_node("Body") as CollisionShape3D).shape as CapsuleShape3D
	check(capsule.radius < d.species.body_radius, "The collision shrinks (%.2f)" % capsule.radius)
	if d.model != null:
		check(d.model.def == d.def, "The model is rebuilt for the stage")
	check(await wait_for_landing(20.0), "The hatchling stands")
	await _shot("hatchling")

	# It runs slower.
	var speed := await _run_speed(d)
	note("hatchling_run", speed)
	check(speed > adult_run * 0.3 and speed < adult_run * 0.7, "A hatchling runs at about half speed (%.1f of %.1f m/s)" % [speed, adult_run])

	# It flies, but its wings tire within a few seconds.
	d.input.flap = true
	await wait_seconds(1.0)
	check(d.motion.mode == DragonMode.AIR, "A hatchling can take off (%s)" % DragonMode.NAMES[d.motion.mode])
	var t_flap := game_msec()
	while not d.vitals.exhausted and game_msec() - t_flap < 15000:
		await get_tree().physics_frame
	var flap_s := (game_msec() - t_flap) / 1000.0 + 1.0
	note("hatchling_flap_seconds", flap_s)
	check(d.vitals.exhausted and flap_s < 5.0, "and is out of stamina after %.1f s of flapping" % flap_s)
	d.input.clear()
	d.input.move = Vector2(0.0, -1.0)  # brake down
	check(await wait_for_landing(30.0), "then glides down and lands (%s)" % DragonMode.NAMES[d.motion.mode])
	d.input.clear()
	DebugConsole.execute("setvital stamina 100")

	# Time makes it a juvenile: day 1.95, fast time.
	DebugConsole.execute("grow 1.95")
	check(d.stage.id == &"hatchling", "Day 1.95 is still a hatchling")
	session.world.clock.time_scale = 30.0  # 0.05 day = 60 s / 30 = 2 s
	var t0 := game_msec()
	while d.stage.id == &"hatchling" and game_msec() - t0 < 8000:
		await get_tree().physics_frame
	session.world.clock.time_scale = 1.0
	note("grew_after_ms", game_msec() - t0)
	check(d.stage.id == &"juvenile", "Time should make it a juvenile (%s, day %.3f)" % [d.stage.id, d.age_days])
	check(d.ability != null and d.ability.damage_per_second < AbilityDef.load_by_id(d.species.ability).damage_per_second, "A juvenile has a weaker ability")
	note("age", DebugConsole.execute("age"))
	check(await wait_for_landing(20.0), "The juvenile stands")
	await _shot("juvenile")
	# A juvenile flies.
	d.input.flap = true
	await wait_seconds(1.0)
	check(d.motion.mode == DragonMode.AIR, "A juvenile can take off")
	d.input.clear()
	d.input.move = Vector2(0.0, -1.0)  # brake down
	check(await wait_for_landing(20.0), "and land (%s)" % DragonMode.NAMES[d.motion.mode])
	d.input.clear()

	note("grow_adolescent", DebugConsole.execute("grow adolescent"))
	check(await wait_for_landing(20.0), "The adolescent stands")
	await _shot("adolescent")

	# A young dragon's body is left at its size.
	DebugConsole.execute("grow juvenile")
	var dead_at := d.global_position
	DebugConsole.execute("kill")
	DebugConsole.execute("respawn")
	var body: FoodItem = null
	for it: FoodItem in world().items.items.values():
		if it.dragon_type == d.species.id:
			body = it
	check(body != null and is_equal_approx(body.scale, 0.5) and body.position.distance_to(dead_at) < 1.0, "A dead juvenile leaves a body half the size")
	if body != null:
		check(body.total_food() < d.species.corpse_meat * 0.2, "with an eighth of the meat (%.0f)" % body.total_food())
	check(d.stage.id == &"adult", "The next life starts at the start stage (scenarios: adult; %s)" % d.stage.id)

	note("grow_adult", DebugConsole.execute("grow adult"))
	check(d.stage.id == &"adult" and is_equal_approx(d.def.run_speed, adult_run), "grow adult gives back the adult numbers")
	check(await wait_for_landing(20.0), "The adult stands")
	await _shot("adult")
	check(DebugConsole.execute("grow baby").begins_with("Unknown"), "An unknown stage is refused")


func _shot(label: String) -> void:
	if is_headless():
		return
	var d := dragon()
	main().dragon_camera.yaw = d.motion.yaw + PI * 0.6
	main().dragon_camera.pitch = -0.25
	await wait_seconds(0.6)
	await screenshot(label)


## Top running speed over a short dash (m/s).
func _run_speed(d: Dragon) -> float:
	d.input.look_yaw = d.motion.yaw
	d.input.move = Vector2(0.0, 1.0)
	d.input.sprint = true
	await wait_seconds(1.5)
	var best := 0.0
	for i in 30:
		await get_tree().physics_frame
		best = maxf(best, d.motion.horizontal_speed())
	d.input.clear()
	return best

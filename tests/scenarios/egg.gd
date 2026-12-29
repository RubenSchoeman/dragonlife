extends Scenario
## Phase 8 task 2: the egg. `egg` makes the player an egg where it stands:
## drawn as an egg, it cannot move, eat, bite or dig (move keys only rock
## it, each rock a second off the hatching time), its bars do not drain, the HUD counts down to hatching. Time
## (fast-forwarded) hatches it into a hatchling on the same spot, with the
## shell halves left behind. Screenshots: egg, egg_rocking, hatched.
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
	check(await wait_for_landing(60.0), "The dragon should land after spawning")

	note("egg", DebugConsole.execute("egg"))
	check(d.is_egg() and d.stage.id == &"egg", "egg makes an egg (%s)" % d.stage.id)
	check(d.age_days == 0.0, "aged 0 (%.3f)" % d.age_days)
	check(d.ability == null, "An egg has no ability")
	check(d.vitals.health.is_full() and d.vitals.food.is_full(), "A fresh egg has full bars")
	if World.has_visuals():
		check(d.egg_model != null and d.model == null, "It is drawn as an egg, not a dragon")
	check(await wait_for_landing(10.0), "The egg rests on the ground")
	var at := d.global_position
	var left := session.hatch_seconds_left(d)
	note("hatch_in", left)
	check(left > 100.0 and left <= 120.0, "It hatches in about 2 minutes at normal speed (%.0f s)" % left)
	await _shot("egg")

	# Movement keys only rock it; flap, eat, bite, claw, dig do nothing.
	var food := d.vitals.food.value
	var water := d.vitals.water.value
	var bites := player.bites
	session.spawn_food(FoodDef.load_by_id(&"meat"), d.mouth())
	var left_before := session.hatch_seconds_left(d)
	var t_rock := game_msec()
	d.input.look_yaw = d.motion.yaw
	d.input.move = Vector2(0.0, 1.0)
	d.input.sprint = true
	d.input.flap = true
	d.input.eat = true
	await wait_seconds(0.4)
	check(d.wobbling, "Holding a move key rocks the egg")
	check(DragonState.capture(d).wobbling, "and others are told (wobble flag)")
	d.input.bite = true
	d.input.claw = true
	await wait_seconds(0.4)
	d.input.bite = false
	d.input.claw = false
	await wait_seconds(0.4)
	d.input.bite = true
	d.input.dig = true
	d.input.dig_target = d.chest() + Vector3.DOWN
	await wait_seconds(1.5)
	if d.egg_model != null:
		check(absf(d.egg_model.tilt) > 0.0 or d.wobbling, "The drawn egg tilts")
		await _shot("egg_rocking")
	check(d.global_position.distance_to(at) < 0.3, "The egg does not move (%.2f m)" % d.global_position.distance_to(at))
	check(d.motion.mode == DragonMode.GROUND, "nor take off")
	check(not d.eating and is_equal_approx(d.vitals.food.value, food), "nor eat (food %.2f -> %.2f)" % [food, d.vitals.food.value])
	check(player.bites == bites, "nor bite")
	check(player.digs == 0, "nor dig (%d)" % player.digs)
	check(session.try_dig(multiplayer.get_unique_id(), d.chest() + Vector3.DOWN) == "an egg cannot dig", "The server refuses an egg's digging")
	check(session.combat.bite(multiplayer.get_unique_id()) == "an egg", "and its bites")
	check(is_equal_approx(d.vitals.water.value, water), "An egg does not get thirsty")
	d.input.clear()
	var rocked_s := (game_msec() - t_rock) / 1000.0
	var saved := left_before - session.hatch_seconds_left(d) - rocked_s
	note("rocking_saved_seconds", saved)
	# Each rock takes a second off: ROCK_RATE rocks a second while rocking.
	var expected := rocked_s * GrowthRules.ROCK_RATE
	check(absf(saved - expected) < expected * 0.25, "Rocking for %.1f s takes %.1f s off the hatching time (expected ~%.1f)" % [rocked_s, saved, expected])
	await wait_seconds(0.3)
	check(not d.wobbling, "Letting go stops the rocking")
	note("age", DebugConsole.execute("age"))

	# Time hatches it: 0.1 day at time scale 60 is 2 s.
	session.world.clock.time_scale = 60.0
	var t0 := game_msec()
	while d.is_egg() and game_msec() - t0 < 8000:
		await get_tree().physics_frame
	session.world.clock.time_scale = 1.0
	note("hatched_after_ms", game_msec() - t0)
	check(d.stage.id == &"hatchling", "Time hatches the egg into a hatchling (%s, day %.3f)" % [d.stage.id, d.age_days])
	check(d.global_position.distance_to(at) < 1.0, "on the same spot")
	if World.has_visuals():
		check(d.model != null and d.egg_model == null, "drawn as a dragon again")
		check(d.get_parent().get_node_or_null("EggShells") != null, "with the shell halves left on the ground")
	check(await wait_for_landing(10.0), "The hatchling stands")
	# A hatchling can walk.
	d.input.look_yaw = d.motion.yaw
	d.input.move = Vector2(0.0, 1.0)
	await wait_seconds(1.0)
	d.input.clear()
	check(d.global_position.distance_to(at) > 1.0, "and walks off (%.1f m)" % d.global_position.distance_to(at))
	if not is_headless():
		main().dragon_camera.yaw = d.motion.yaw + PI
		await _shot("hatched")

	DebugConsole.execute("grow adult")
	check(d.stage.id == &"adult", "grow adult brings the adult back")


func _shot(label: String) -> void:
	if is_headless():
		return
	var d := dragon()
	main().dragon_camera.yaw = d.motion.yaw + PI * 0.6
	main().dragon_camera.pitch = -0.3
	await wait_seconds(0.6)
	await screenshot(label)

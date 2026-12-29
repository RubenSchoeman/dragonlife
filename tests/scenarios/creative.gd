extends Scenario
## Phase 5: creative mode. Turning it on fills the vitals; nothing drains,
## nothing hurts (starving, falls, `hurt`), `kill` is refused, and the dragon
## can flap for far longer than its stamina would last. Turning it off
## brings the drain back.

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 150.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var player: NetPlayer = session.players[multiplayer.get_unique_id()]
	var v := d.vitals
	check(await wait_for_landing(60.0), "The dragon should land after spawning")

	DebugConsole.execute("setvital food 30")
	DebugConsole.execute("setvital health 60")
	note("creative_on", DebugConsole.execute("creative on"))
	check(session.settings.creative, "creative on should switch it on")
	for s in Vitals.STATS:
		check(v.stat(s).is_full(), "%s should be filled when creative mode is turned on" % s)
	check(DebugConsole.execute("creative") == "Creative mode is on", "creative with no argument reports the state")
	check(session.settings.describe().contains("creative on"), "settings should list creative mode")

	# No drain, no damage.
	await wait_seconds(2.0)
	check(v.food.is_full() and v.water.is_full(), "Food and water should not drain in creative mode")
	DebugConsole.execute("setvital food 0")
	DebugConsole.execute("setvital water 0")
	await wait_seconds(2.0)
	check(v.health.is_full(), "Starving should not hurt in creative mode (%.1f)" % v.health.value)
	DebugConsole.execute("setvital food 100")
	DebugConsole.execute("setvital water 100")
	DebugConsole.execute("hurt 50")
	check(v.health.is_full(), "hurt should do nothing in creative mode")
	note("kill", DebugConsole.execute("kill"))
	check(DebugConsole.execute("kill").contains("cannot die") and not v.dead, "kill should be refused in creative mode")
	await wait_frames(5)
	await screenshot("hud")

	# Flap for longer than stamina lasts (~12 s), sprinting. North-east,
	# between the test level's wall and pillar: flown into a block with W
	# held it would grab on and climb (climbing.md).
	var start := d.global_position
	var inland := world().shape.find_land(Vector2(start.x, start.z) + Vector2(300.0, 300.0))
	var heading := -PI * 0.25
	d.input.look_yaw = heading
	main().dragon_camera.yaw = heading
	d.input.flap = true
	d.input.sprint = true
	d.input.move = Vector2(0.0, 1.0)
	var t0 := game_msec()
	var min_stamina := v.stamina.value
	var ever_exhausted := false
	while game_msec() - t0 < 20000:
		await get_tree().physics_frame
		min_stamina = minf(min_stamina, v.stamina.value)
		ever_exhausted = ever_exhausted or v.exhausted
	note("flight", {"min_stamina": min_stamina, "height": d.global_position.y - start.y, "mode": DragonMode.NAMES[d.motion.mode]})
	check(not ever_exhausted and min_stamina >= v.stamina.max_value - 0.01, "20 s of sprint-flapping should cost no stamina in creative mode (min %.1f)" % min_stamina)
	check(d.motion.mode == DragonMode.AIR and d.motion.flapping, "The dragon should still be flapping after 20 s")

	# Dive into the ground from a fresh drop (heading for the highest land
	# around, away from water): no fall damage.
	d.input.clear()
	var ground := world().shape.height_at(inland.x, inland.y)
	var best_yaw := 0.0
	var best_h := -INF
	for i in 8:
		var yaw := TAU * i / 8.0
		var p := inland + Vector2(-sin(yaw), -cos(yaw)) * 60.0
		var h := world().shape.height_at(p.x, p.y)
		if h > best_h:
			best_h = h
			best_yaw = yaw
	session.teleport_local(Vector3(inland.x, ground + 35.0, inland.y))
	d.motion.yaw = best_yaw
	d.input.look_yaw = best_yaw
	check(await wait_for_area(Vector3(inland.x, ground, inland.y), 60.0), "The terrain round the drop should load")
	# Right after a teleport the dragon may still think it stands on the
	# floor it left: let it start falling first.
	await wait_physics_frames(15)
	player.last_fall_impact = 0.0
	d.input.descend = true
	t0 = game_msec()
	while d.motion.mode != DragonMode.AIR and game_msec() - t0 < 20000:
		await get_tree().physics_frame
	while d.motion.mode == DragonMode.AIR and game_msec() - t0 < 30000:
		await get_tree().physics_frame
	await wait_physics_frames(3)
	d.input.clear()
	note("dive", {"impact": player.last_fall_impact, "mode": DragonMode.NAMES[d.motion.mode], "health": v.health.value})
	check(player.last_fall_impact > d.def.fall_damage_speed, "The dive should be a hard landing (%.1f m/s)" % player.last_fall_impact)
	check(v.health.is_full() and not v.dead, "A hard landing should not hurt in creative mode (%.1f)" % v.health.value)

	# Off again: the drain is back.
	note("creative_off", DebugConsole.execute("creative off"))
	check(not session.settings.creative, "creative off should switch it off")
	await wait_seconds(2.0)
	check(not v.food.is_full(), "Food should drain again with creative mode off (%.2f)" % v.food.value)
	DebugConsole.execute("hurt 10")
	check(v.health.value < v.health.max_value, "hurt should work again with creative mode off")

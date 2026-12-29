extends Scenario
## Phase 5: a dragon at zero health dies, lies on its side ignoring input,
## and comes back at the spawn point with full vitals after 5 s (or at once
## with `respawn`), leaving its dead body behind. Hard landings hurt; gentle ones do not; starving kills.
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
	var v := d.vitals
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	check(v.health.is_full(), "Landing from the spawn drop should not hurt (%.1f)" % v.health.value)
	var spawn := session._spawn_point(0)

	# Walk away from the spawn point so the respawn can be seen.
	var away := world().shape.find_land(Vector2(spawn.x, spawn.z) + Vector2(80.0, 60.0))
	session.teleport_local(Vector3(away.x, world().shape.height_at(away.x, away.y) + 1.0, away.y))
	check(await wait_for_landing(30.0), "The dragon should land away from the spawn")

	# Hurt.
	note("hurt", DebugConsole.execute("hurt 30"))
	check(is_equal_approx(v.health.value, 70.0), "hurt 30 should leave 70 health (%.1f)" % v.health.value)

	# Kill: dead, lies still, ignores input.
	note("kill", DebugConsole.execute("kill"))
	check(v.dead, "kill should kill")
	await wait_physics_frames(2)
	check(DragonState.capture(d).dead, "The dragon's network state should say it is dead")
	check(v.respawn_in > 4.0 and v.respawn_in <= Session.RESPAWN_SECONDS, "The respawn countdown should start at 5 s (%.2f)" % v.respawn_in)
	var dead_at := d.global_position
	d.input.move = Vector2(0.0, 1.0)
	d.input.flap = true
	d.input.eat = true
	main().dragon_camera.yaw = d.motion.yaw + PI * 0.5
	await wait_seconds(1.5)
	await screenshot("dead")
	main().dragon_camera.yaw = d.motion.yaw
	note("moved_while_dead", d.global_position.distance_to(dead_at))
	check(d.global_position.distance_to(dead_at) < 0.5, "A dead dragon should not move (%.2f m)" % d.global_position.distance_to(dead_at))
	check(d.motion.mode == DragonMode.GROUND and not d.eating, "A dead dragon should not take off or eat")
	if d.model != null:
		check(absf(d.model.animator.body_roll - DragonAnimator.DEAD_ROLL) < 0.3, "The body should be rolled onto its side")
	check(DebugConsole.execute("kill") == "Already dead", "kill on a dead dragon says so")
	d.input.clear()

	# Comes back by itself at the spawn point.
	var t0 := game_msec()
	while v.dead and game_msec() - t0 < 8000:
		await get_tree().physics_frame
	note("respawn_after_ms", game_msec() - t0)
	check(not v.dead, "The dragon should come back within 5 s")
	for s in Vitals.STATS:
		check(v.stat(s).is_full(), "%s should be full after respawning" % s)
	var flat_dist := Vector2(d.global_position.x - spawn.x, d.global_position.z - spawn.z).length()
	check(flat_dist < 2.0, "The dragon should be back at the spawn point (%.1f m away)" % flat_dist)
	check(player.deaths == 1, "One death counted (%d)" % player.deaths)
	# The body stays where it fell, as a dead dragon of its species.
	var body: FoodItem = null
	for it: FoodItem in world().items.items.values():
		if it.dragon_type == d.def.id:
			body = it
	check(body != null and body.position.distance_to(dead_at) < 1.0, "A dead %s dragon lies where it died" % d.def.id)
	if body != null:
		note("corpse", [body.total_food(), body.rot_at - world().clock.seconds, body.yaw])
		check(body.rot_at > world().clock.seconds + 60.0, "and rots away later")
	check(await wait_for_landing(30.0), "The dragon should stand at the spawn point")
	await screenshot("respawned")

	# Hard landing: dive into the ground from high up.
	var ground := world().shape.height_at(away.x, away.y)
	# Not too high: a dive goes forward fast, and right after a teleport the
	# terrain ahead has not loaded yet.
	# Head for the highest land around, away from any water.
	var best_yaw := 0.0
	var best_h := -INF
	for i in 8:
		var yaw := TAU * i / 8.0
		var p := away + Vector2(-sin(yaw), -cos(yaw)) * 60.0
		var h := world().shape.height_at(p.x, p.y)
		if h > best_h:
			best_h = h
			best_yaw = yaw
	session.teleport_local(Vector3(away.x, ground + 35.0, away.y))
	d.motion.yaw = best_yaw
	d.input.look_yaw = best_yaw
	check(await wait_for_area(Vector3(away.x, ground, away.y), 60.0), "The terrain round the drop should load")
	d.input.descend = true
	t0 = game_msec()
	while d.motion.mode != DragonMode.AIR and game_msec() - t0 < 20000:
		await get_tree().physics_frame
	check(d.motion.mode == DragonMode.AIR, "Dropped from high up, the dragon should be in the air")
	while d.motion.mode != DragonMode.GROUND and game_msec() - t0 < 20000:
		await get_tree().physics_frame
	await wait_physics_frames(3)
	d.input.clear()
	note("dive_impact", player.last_fall_impact)
	note("health_after_dive", v.health.value)
	check(player.last_fall_impact > d.def.fall_damage_speed, "A dive into the ground should be a hard landing (%.1f m/s)" % player.last_fall_impact)
	check(v.health.value < 95.0 and not v.dead, "A dive into the ground should hurt but not kill (%.1f)" % v.health.value)

	# Respawn command, then starving to death.
	note("respawn", DebugConsole.execute("respawn"))
	check(v.health.is_full() and not v.dead, "respawn should refill the vitals")
	check(await wait_for_landing(30.0), "The dragon should land after respawn")
	DebugConsole.execute("setvital health 2")
	DebugConsole.execute("setvital food 0")
	await wait_seconds(3.0)
	check(v.dead or player.deaths == 2, "Starving with 2 health should kill within 3 s")
	DebugConsole.execute("respawn")
	check(not v.dead, "respawn brings a dead dragon back at once")

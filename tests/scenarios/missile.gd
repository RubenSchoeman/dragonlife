extends Scenario
## Phase 17 task 1: shots no dragon fired (an archer's arrow, a catapult's
## stone), from the `missile` console command. An arrow from 40 m hits a
## dragon standing still and hurts it a little; a stone hurts a lot, but
## not the deer beside the dragon, and knocks no crater. With a renderer:
## an arrow and a stone in flight. See docs/design/siege.md.

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 90.0


func wants_fauna() -> bool:
	return true


func run() -> void:
	var session := main().session
	var d := dragon()
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	DebugConsole.execute("grow adult")
	session.fauna.paused = true
	await wait_seconds(1.0)
	var health := d.vitals.health
	health.fill()
	var stats := session.abilities.stats

	# An arrow from 40 m in front, 20 m up (the ground before the dragon
	# rises: a flatter shot would hit it).
	var full := health.value
	var said := DebugConsole.execute("missile arrow 40 20")
	check(said.contains("arrow"), "missile arrow shoots one (%s)" % said)
	check(session.abilities.projectiles.size() == 1, "An arrow is in flight")
	var p: Projectile = session.abilities.projectiles.values()[0]
	check(not p.by_dragon() and p.creature_id == 0, "It is no dragon's")
	if not is_headless():
		await wait_seconds(0.3)
		_look_at(p.position, d.global_position)
		await screenshot("arrow")
	var waited := await _wait_shots_done(5.0)
	var lost := full - health.value
	note("arrow_loss", lost)
	note("arrow_flight_s", waited)
	check(int(stats.get("human_hits", 0)) == 1, "The arrow hit the dragon (%s)" % [stats])
	check(lost > 1.0 and lost < 10.0, "and hurt it a little (%.1f)" % lost)
	check(int(stats.get("shot_hits", 0)) == 0, "It counts as no dragon's hit")

	# A catapult stone, with a deer standing beside the dragon.
	var side := d.motion.forward().cross(Vector3.UP).normalized()
	var at := d.global_position + side * (CombatRules.dragon_radius(d.def) + 1.0)
	at.y = world().shape.height_at(at.x, at.z)
	var deer := session.fauna.spawn(ContentRegistry.get_def("fauna", &"deer") as FaunaDef, 1.0, at)
	await wait_physics_frames(2)
	var deer_health := deer.health
	health.fill()
	full = health.value
	var craters := int(stats.get("craters", 0))
	DebugConsole.execute("missile catapult_stone 70")
	if not is_headless():
		await wait_seconds(1.0)
		var stone: Projectile = session.abilities.projectiles.values()[0] if not session.abilities.projectiles.is_empty() else null
		if stone != null:
			_look_at(stone.position, d.global_position)
			await screenshot("stone")
	await _wait_shots_done(8.0)
	lost = full - health.value
	note("stone_loss", lost)
	check(int(stats.get("human_hits", 0)) == 2, "The stone hit the dragon (%s)" % [stats])
	check(lost > 20.0, "and hurt it badly (%.1f)" % lost)
	check(is_equal_approx(deer.health, deer_health), "The deer beside it is unhurt (%.1f of %.1f)" % [deer.health, deer_health])
	check(int(stats.get("craters", 0)) == craters, "No crater")
	check(session.abilities.projectiles.is_empty(), "Nothing is left in flight")
	session.fauna.paused = false


## Waits until no shot is in flight; returns the seconds waited.
func _wait_shots_done(limit: float) -> float:
	var waited := 0.0
	while not main().session.abilities.projectiles.is_empty() and waited < limit:
		await wait_physics_frames(6)
		waited += 0.1
	return waited


func _look_at(shot: Vector3, target: Vector3) -> void:
	var cam := camera()
	var side := (target - shot).cross(Vector3.UP).normalized()
	cam.global_position = shot + side * 6.0 + Vector3.UP * 1.5
	cam.look_at(shot)
	cam.sync_look()

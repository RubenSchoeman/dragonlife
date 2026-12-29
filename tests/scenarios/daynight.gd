extends Scenario
## Phase 1: day/night cycle. The clock runs, the debug commands set it, and
## (with a renderer) the light follows it.
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []


func run() -> void:
	var w := world()
	var cam := camera()
	var clock := w.clock
	var before := clock.seconds
	await wait_seconds(0.5)
	check(clock.seconds > before, "The clock should run")

	DebugConsole.execute("timescale 100")
	before = clock.seconds
	await wait_seconds(0.5)
	check(clock.seconds - before > 30.0, "timescale 100 should make time pass much faster")
	DebugConsole.execute("timescale 0")

	var spot := w.biomes.find(w.shape, &"forest", Vector2(cam.position.x, cam.position.z))
	if spot == Vector2.INF:  # the test level has no forest: where it is
		spot = Vector2(cam.position.x, cam.position.z)
	cam.position = Vector3(spot.x, w.shape.height_at(spot.x, spot.y) + 25.0, spot.y)
	cam.aim_at(cam.position + Vector3(-80.0, -8.0, 30.0))

	var day := clock.day()
	for step: Array in [[12.0, "noon"], [18.4, "dusk"], [0.0, "night"], [6.6, "dawn"]]:
		var hour: float = step[0]
		var label: String = step[1]
		check(DebugConsole.execute("time %f" % hour).begins_with("Day"), "`time` should report the time")
		check(absf(clock.hour() - hour) < 0.01, "Clock should read %.1f h" % hour)
		if is_headless():
			continue
		await wait_seconds(3.0 if label == "noon" else 1.0)
		note(label + "_light", snappedf(w.sky.light.light_energy, 0.01))
		match label:
			"noon":
				check(w.sky.light.light_energy > 1.0, "Noon should be bright")
				check(w.sky.light.global_transform.basis.z.y > 0.5, "The noon sun should be high")
			"night":
				check(w.sky.light.light_energy < 0.2, "Night should be dark")
	check(clock.day() == day + 1, "Passing midnight should start a new day")

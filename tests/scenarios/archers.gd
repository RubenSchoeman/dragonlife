extends Scenario
## Phase 17 task 2: archers shoot. Three archers 40 m from an adult dragon
## standing still: they stop, draw and shoot; most arrows hit and it loses
## health. Three more at 115 m: they shoot too, but most arrows miss. With
## a renderer: an archer at full draw. See docs/design/siege.md, "Archer aim".
const TAGS := ["smoke"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 120.0


func wants_fauna() -> bool:
	return true


func run() -> void:
	var session := main().session
	var d := dragon()
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	DebugConsole.execute("grow adult")
	DebugConsole.execute("killall")
	await wait_seconds(1.0)
	var stats := session.abilities.stats

	var near := await _volley(40.0, 12.0)
	note("near", near)
	check(near["shots"] >= 6, "Archers at 40 m shoot (%d arrows)" % near["shots"])
	check(near["shooting"], "standing in SHOOT")
	check(near["lost"] > 4.0, "The dragon loses health (%.1f)" % near["lost"])
	check(near["rate"] >= 0.5, "Most near arrows hit (%.0f %%)" % (near["rate"] * 100.0))
	check(int(stats.get("shot_hits", 0)) == 0, "No arrow counts as a dragon's hit")

	var far := await _volley(115.0, 15.0)
	note("far", far)
	check(far["shots"] >= 6, "Archers at 115 m shoot too (%d arrows)" % far["shots"])
	check(far["rate"] < near["rate"], "but hit less often (%.0f %% vs %.0f %%)" % [far["rate"] * 100.0, near["rate"] * 100.0])
	DebugConsole.execute("killall")


## Three archers `dist` m in front (turned first to a heading where no hill
## stands between); waits `seconds`. Returns shots, hit rate, health lost
## and whether one stood shooting.
func _volley(dist: float, seconds: float) -> Dictionary:
	var session := main().session
	var d := dragon()
	var stats := session.abilities.stats
	DebugConsole.execute("killall")
	await wait_seconds(0.5)
	d.vitals.health.fill()
	var full := d.vitals.health.value
	var shots0 := int(stats.get("human_shots", 0))
	var hits0 := int(stats.get("human_hits", 0))
	var heading := _clear_heading(dist)
	note("heading_%d" % int(dist), heading)
	if not is_nan(heading):
		d.motion.yaw = heading
	note("spawn_%d" % int(dist), DebugConsole.execute("human archer 3 %d" % int(dist)))
	var shooting := false
	var shot_pic := false
	var waited := 0.0
	while waited < seconds:
		await wait_seconds(0.25)
		waited += 0.25
		for c: Creature in session.fauna.sim.creatures.values():
			if c.def is HumanDef and c.state == Creature.State.SHOOT:
				shooting = true
				if not is_headless() and not shot_pic and dist < 50.0 and waited > 4.0:
					shot_pic = true
					var cam := camera()
					var side := c.forward().cross(Vector3.UP).normalized()
					cam.global_position = c.position + side * 3.5 + c.forward() * 1.5 + Vector3.UP * 1.6
					cam.aim_at(c.position + Vector3.UP * 1.3)
					await wait_frames(10)
					await screenshot("archer")
		d.vitals.health.value = maxf(d.vitals.health.value, 20.0)  # never dies here
	# Let the last arrows land.
	await wait_seconds(3.0)
	var shots := int(stats.get("human_shots", 0)) - shots0
	var hits := int(stats.get("human_hits", 0)) - hits0
	return {"shots": shots, "hits": hits, "rate": float(hits) / maxf(shots, 1.0),
			"lost": full - d.vitals.health.value, "shooting": shooting}


## A heading (rad) with no ground over the line from an archer `dist` m
## out to the dragon's middle (NAN = none found).
func _clear_heading(dist: float) -> float:
	var d := dragon()
	var shape := world().shape
	var to := CombatRules.dragon_centre(d.def, d.global_position)
	for i in 24:
		var yaw := d.motion.yaw + TAU * i / 24.0
		var at := d.global_position + Vector3(-sin(yaw), 0.0, -cos(yaw)) * dist
		var from := Vector3(at.x, shape.height_at(at.x, at.z) + 1.4, at.z)
		var clear := true
		for k in range(1, 20):
			var q := from.lerp(to, k / 20.0)
			if shape.height_at(q.x, q.z) > q.y - 0.8:
				clear = false
				break
		if clear:
			return yaw
	return NAN

extends Scenario
## A dug hole and a trip away (found in Phase 10): after digging near home,
## going a few hundred metres off and coming back, the ground at home loads
## at full detail again (the dragon can stand and move) and the hole is
## still dug. With a memory stream on the terrain a 340 m trip left the
## dragon frozen at home.

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 200.0


func run() -> void:
	var d := dragon()
	check(await wait_for_landing(60.0), "The dragon lands at the start")
	var home := d.global_position
	var dig_at := Vector3(home.x + 6.0, world().shape.height_at(home.x + 6.0, home.z), home.z)
	main().session.dig_at(DigOp.remove_sphere(dig_at, 2.5))
	await wait_seconds(1.0)
	var hole := dig_at + Vector3(0.0, -1.5, 0.0)
	check(world().voxel_sdf(hole) > 0.3, "A hole is dug beside it (%.2f)" % world().voxel_sdf(hole))
	for dist: float in [340.0, 3000.0, 700.0]:
		var p := home + Vector3(dist, 0.0, 0.0)
		p.y = maxf(world().shape.height_at(p.x, p.z), TerrainShape.SEA_LEVEL) + 1.0
		main().session.teleport_local(p)
		await wait_seconds(4.0)
		main().session.teleport_local(home + Vector3.UP * 0.5)
		var t0 := Time.get_ticks_msec()
		var back := await wait_for_landing(30.0)
		note("back_from_%d_ms" % int(dist), Time.get_ticks_msec() - t0)
		check(back, "Back from %.0f m away the dragon stands at home again" % dist)
		if not back:
			continue
		await wait_seconds(0.5)
		check(world().voxel_sdf(hole) > 0.3, "and the hole is still dug (%.2f)" % world().voxel_sdf(hole))
		d.input.look_yaw = d.motion.yaw
		d.input.move = Vector2(-1.0, 0.0)
		await wait_seconds(1.5)
		d.input.clear()
		check(d.global_position.distance_to(home) > 1.5, "and it can walk (%.1f m)" % d.global_position.distance_to(home))
		await wait_seconds(0.3)

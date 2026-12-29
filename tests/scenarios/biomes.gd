extends Scenario
## Phase 1: every biome exists near spawn, the debug commands reach it, and
## the terrain loads there. Takes a screenshot of each with a real renderer.
const TAGS := ["world"]


func timeout_seconds() -> float:
	return 240.0


func run() -> void:
	var w := world()
	var cam := camera()
	var start := Vector2(cam.position.x, cam.position.z)
	check(w.biomes.all().size() >= 7, "At least seven biomes should be loaded")
	check(DebugConsole.execute("where").contains("biome"), "`where` should report the biome")

	for def in w.biomes.all():
		var id := def.id
		var spot := w.biomes.find(w.shape, id, start)
		check(spot != Vector2.INF, "Biome %s should exist within 12 km of spawn" % id)
		if spot == Vector2.INF:
			continue
		note("%s_distance_m" % id, snappedf(spot.distance_to(start), 1.0))
		cam.position = Vector3(start.x, 500.0, start.y)
		DebugConsole.execute("findbiome %s" % id)
		check(Vector2(cam.position.x, cam.position.z).distance_to(spot) < 1.0, "findbiome %s should move the camera there" % id)
		check(w.biome_at(cam.position.x, cam.position.z).id == id, "Camera should now be in %s" % id)
		check(not is_nan(await wait_for_ground(spot.x, spot.y)), "Terrain should load in %s" % id)
		if not is_headless():
			cam.position.y += 30.0
			cam.aim_at(cam.position + Vector3(120.0, -55.0, 90.0))
			await wait_seconds(7.0)
			await screenshot(id)

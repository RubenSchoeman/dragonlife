extends Scenario
## Phase 1: sea and lakes. Terrain under water really is below sea level, and
## the water surface follows the camera.
const TAGS := ["world"]


func timeout_seconds() -> float:
	return 150.0


func run() -> void:
	var w := world()
	var cam := camera()
	var shape := w.shape
	var start := Vector2(cam.position.x, cam.position.z)

	for kind: String in ["sea", "lake"]:
		var spot := shape.find_water(start, 4.0, kind == "lake")
		check(spot != Vector2.INF, "There should be a %s within 8 km of spawn" % kind)
		if spot == Vector2.INF:
			continue
		note(kind + "_at", [spot.x, spot.y])
		note(kind + "_depth", shape.water_depth_at(spot.x, spot.y))
		cam.position = Vector3(spot.x, 60.0, spot.y)
		var bed := await wait_for_ground(spot.x, spot.y)
		check(not is_nan(bed), "The %s bed should load" % kind)
		check(bed < TerrainShape.SEA_LEVEL - 3.0, "The %s bed should be below sea level (got %.1f)" % [kind, bed])
		check(shape.is_in_water(Vector3(spot.x, -1.0, spot.y)), "A point just under the %s surface is in water" % kind)
		check(not shape.is_in_water(Vector3(spot.x, 1.0, spot.y)), "A point above the %s surface is not in water" % kind)
		if not is_headless():
			var shore := shape.find_land(spot, 2000.0, 16.0)
			var dir := (shore - spot).normalized()
			cam.position = Vector3(spot.x - dir.x * 60.0, 25.0, spot.y - dir.y * 60.0)
			cam.aim_at(Vector3(shore.x, 0.0, shore.y))
			await wait_seconds(8.0)
			check(w.water.position.distance_to(Vector3(cam.position.x, 0.0, cam.position.z)) < 100.0, "Water plane should follow the camera")
			await screenshot(kind)

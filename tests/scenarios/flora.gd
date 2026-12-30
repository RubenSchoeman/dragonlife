extends Scenario
## Phase 1: flora. Plants from FloraScatter stand on the loaded ground, and
## (with a renderer) the flora layer fills in around the camera.
const TAGS := ["visual", "world"]


func timeout_seconds() -> float:
	return 180.0


func run() -> void:
	var w := world()
	var cam := camera()
	DebugConsole.execute("findbiome forest")
	var here := cam.position
	check(w.biome_at(here.x, here.z).id == &"forest", "Camera should be in a forest")

	var plants := w.flora_in_cell_at(here.x, here.z)
	check(plants.has(&"pine") or plants.has(&"oak"), "A forest cell should have trees")
	var checked := 0
	for id: StringName in plants:
		var data: PackedFloat32Array = plants[id]
		var def := w.flora.get_by_id(id)
		var ground := await wait_for_ground(data[0], data[2])
		check(not is_nan(ground), "Ground should load under a %s" % id)
		var base := data[1] + def.sink * data[4]
		check(absf(ground - base) < 1.5, "%s should stand on the ground (ground %.2f, plant %.2f)" % [id, ground, base])
		checked += 1
	note("types_checked", checked)

	if is_headless():
		check(w.flora_layer == null, "A headless run should not create the flora layer")
		return
	var layer := w.flora_layer
	var t0 := Time.get_ticks_msec()
	while not layer.is_settled() and Time.get_ticks_msec() - t0 < 30000:
		await wait_frames(1)
	check(layer.is_settled(), "Flora around the camera should finish loading")
	note("settle_ms", Time.get_ticks_msec() - t0)
	note("plants_shown", layer.plant_count())
	check(layer.plant_count() > 500, "A forest should show many plants (got %d)" % layer.plant_count())
	cam.position.y = w.shape.height_at(here.x, here.z) + 14.0
	cam.aim_at(cam.position + Vector3(60.0, -8.0, 40.0))
	await wait_seconds(5.0)
	await screenshot("forest")
	cam.position.y += 120.0
	cam.aim_at(cam.position + Vector3(200.0, -90.0, 150.0))
	await wait_seconds(5.0)
	await screenshot("forest_high")
	for id: String in ["redwood", "swamp", "desert", "snow", "volcanic", "coast", "plains"]:
		DebugConsole.execute("findbiome " + id)
		cam.position.y -= 14.0
		cam.aim_at(cam.position + Vector3(60.0, -10.0, 40.0))
		await wait_seconds(6.0)
		await screenshot(id)

extends Scenario
## Owner request 2026-12-31 (trees that look at home in the grass): the
## arboretum's trees wear their leaves by distance and by the Leaf distance
## option. With a renderer: each kind up close, and the rows at every level.
## See docs/design/trees.md, "Leaves".
const TEST_LEVEL := true
const TAGS := ["visual"]

const CLOSE_UPS: Array[StringName] = [&"vine_oak", &"willow", &"palm", &"redwood", &"stone_pine", &"spruce", &"swamp_tree"]


func timeout_seconds() -> float:
	return 180.0


func run() -> void:
	if is_headless():
		check(world().flora_layer == null, "A headless run draws no trees")
		return
	var layer := world().flora_layer
	var middle: Vector3 = placed_plant(&"stone_pine")["position"]
	main().hud.visible = false
	var cam := camera()
	for look: Array in [["close", 3000.0, 30.0], ["thin", 3000.0, 330.0], ["bare", 0.0, 330.0]]:
		layer.set_leaf_distance(look[1])
		cam.global_position = middle + Vector3(0.0, 12.0 + look[2] * 0.1, 45.0 + look[2])
		cam.fov = 75.0 if look[2] < 100.0 else 18.0
		cam.look_at(middle + Vector3(0.0, 8.0, 0.0))
		await _settle(layer)
		var st: Dictionary = layer.tier_stats(1)
		note("levels_" + str(look[0]), st.levels)
		var plant := placed_plant(&"redwood")
		var at: Vector3 = plant["position"]
		var level := layer.level_at(at)
		check(level == {"close": FloraLeaves.CLOSE, "thin": FloraLeaves.THIN, "bare": FloraLeaves.SIMPLE}[look[0]] or
				(look[0] == "close" and level == FloraLeaves.FULL), "%s: the redwood wears level %d" % [look[0], level])
		await screenshot(str(look[0]))
	cam.fov = 75.0
	layer.set_leaf_distance(3000.0)
	for id in CLOSE_UPS:
		var plant := placed_plant(id)
		var at: Vector3 = plant["position"]
		var tall := FloraMeshes.build(plant["def"]).get_aabb().end.y * float(plant["scale"])
		cam.global_position = at + Vector3(0.25, 0.3, 1.0).normalized() * minf(tall * 1.1, 22.0)
		cam.look_at(at + Vector3.UP * minf(tall * 0.6, 14.0))
		await _settle(layer)
		await screenshot(String(id))


func _settle(layer: FloraLayer) -> void:
	await wait_seconds(0.5)
	var t0 := Time.get_ticks_msec()
	while not layer.is_settled() and Time.get_ticks_msec() - t0 < 20000:
		await wait_frames(1)
	await wait_seconds(0.3)

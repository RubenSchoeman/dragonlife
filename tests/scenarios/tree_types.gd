extends Scenario
## Owner request 2026-12-30 (redwood forests, vines, more trees per biome):
## every newer kind of tree stands in the test level's arboretum, and a dragon
## climbs the redwood to the top of its climbable trunk and perches there.
## With a renderer: the redwood's row, a picture of each tree, and the climb.
## See docs/design/trees.md.
const TEST_LEVEL := true
const FAST := true
const TAGS := ["visual"]

const START_STAGE := &"adult"
const KINDS: Array[StringName] = [&"redwood", &"maple", &"vine_oak", &"birch", &"poplar", &"wild_cherry", &"willow",
	&"vine_cypress", &"acacia", &"joshua_tree", &"mangrove", &"stone_pine", &"spruce", &"frost_birch", &"charred_pine",
	&"ember_tree"]


func timeout_seconds() -> float:
	return 240.0


func run() -> void:
	var d := dragon()
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	for id in KINDS:
		var plant := placed_plant(id)
		check(not plant.is_empty() and (plant["def"] as FloraDef).climbable, "A %s stands in the arboretum and can be climbed" % id)

	var tree := placed_plant(&"redwood")
	if tree.is_empty():
		return
	var base: Vector3 = tree["position"]
	var scale := float(tree["scale"])
	var height := (tree["def"] as FloraDef).trunk_height * scale
	note("redwood_trunk_m", height)
	check(height > 30.0, "The redwood is a giant (%.0f m of trunk to climb)" % height)
	var cap := d._capsule()
	d.vitals.stamina.value = d.vitals.stamina.max_value
	d.teleport(base + Vector3(0.0, 1.0, DragonClimb.TRUNK_RADIUS * scale + cap.x + 0.6), 0.0)
	check(await wait_for_landing(30.0), "Standing at the redwood's foot")
	d.input.look_yaw = 0.0
	d.input.move = Vector2(0.0, 1.0)
	var t := 0.0
	var clung := false
	var limit := height / d.def.climb_speed + 8.0
	while t < limit:
		clung = clung or d.motion.mode == DragonMode.CLING
		if clung and d.global_position.y + cap.y - base.y > height - DragonClimb.PERCH - 1.0:
			break
		await wait_seconds(0.1)
		t += 0.1
	await wait_seconds(1.0)
	var up := d.global_position.y + cap.y - base.y
	note("climb_s", t)
	check(clung, "Walking into the trunk it climbs")
	check(d.motion.mode == DragonMode.CLING and up > height - DragonClimb.PERCH - 1.5, "It perches at the top (%.1f of %.1f m, %.0f s)" % [up, height, t])
	d.input.move = Vector2.ZERO

	if is_headless():
		return
	var cam := camera()
	cam.global_position = d.global_position + Vector3(16.0, 5.0, 14.0)
	cam.look_at(d.global_position)
	await wait_seconds(3.0)
	await screenshot("climb")
	cam.global_position = base + Vector3(84.0, 22.0, 125.0)
	cam.look_at(base + Vector3(84.0, 16.0, 0.0))
	await wait_seconds(3.0)
	await screenshot("all")
	for id in KINDS:
		var plant := placed_plant(id)
		var at: Vector3 = plant["position"]
		var tall := FloraMeshes.build(plant["def"]).get_aabb().end.y * float(plant["scale"])
		cam.global_position = at + Vector3(0.25, 0.45, 1.0).normalized() * tall * 1.25
		cam.look_at(at + Vector3.UP * tall * 0.5)
		await wait_seconds(0.5)
		await screenshot(String(id))

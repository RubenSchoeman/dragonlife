extends Scenario
## Phase 6: every animal can be spawned and is drawn; grazers run from the
## dragon; a wolf hunts down a rabbit and leaves its corpse; fish keep to
## deep water.
const TAGS := []

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 150.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var fauna := session.fauna
	var w := world()
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	DebugConsole.execute("fauna off")
	DebugConsole.execute("killall")

	# A line-up of every land animal, 120 m from the dragon, standing still.
	fauna.paused = true
	var origin := d.global_position
	var spot := w.shape.find_land(Vector2(origin.x + 120.0, origin.z))
	var lineup := Vector3(spot.x, w.shape.height_at(spot.x, spot.y), spot.y)
	var land: Array[FaunaDef] = []
	for def: FaunaDef in ContentRegistry.all("fauna"):
		if def.behaviour != FaunaDef.FISH:
			land.append(def)
	for i in land.size():
		var p := lineup + Vector3((float(i) - land.size() * 0.5) * 3.0, 0.0, 0.0)
		var c := fauna.spawn(land[i], 1.0, p, 0, -PI * 0.5)
		c.state = Creature.State.GRAZE
		c.timer = 60.0
	check(fauna.sim.creatures.size() == land.size(), "Every land animal spawned (%d)" % fauna.sim.creatures.size())
	var cam := camera()
	cam.global_position = lineup + Vector3(0.0, 3.0, 14.0)
	cam.look_at(lineup + Vector3(0.0, 0.6, 0.0))
	cam.sync_look()
	await wait_seconds(1.5)
	check(w.fauna_layer == null or w.fauna_layer.views.size() == land.size(), "Every animal near the camera is drawn")
	cam.global_position = lineup + Vector3(-9.0, 1.5, 5.0)
	cam.look_at(lineup + Vector3(-6.0, 0.6, 0.0))
	cam.sync_look()
	await wait_seconds(0.5)
	fauna.paused = false
	DebugConsole.execute("killall")
	main().set_freecam(false)

	# Grazers run from a dragon.
	var deer := fauna.spawn(ContentRegistry.get_def("fauna", &"deer"), 1.0, d.global_position + d.motion.forward() * 20.0)
	var start := deer.position.distance_to(d.global_position)
	await wait_seconds(2.0)
	note("deer_flee", [start, deer.position.distance_to(d.global_position), deer.state_name()])
	check(deer.state == Creature.State.FLEE, "A deer 20 m from a dragon flees (%s)" % deer.state_name())
	check(deer.position.distance_to(d.global_position) > start + 8.0, "It gets away from the dragon")
	main().dragon_camera.yaw = d.motion.yaw
	DebugConsole.execute("killall")

	# A wolf hunts a rabbit far from the dragon; the rabbit's corpse stays.
	var hunt_at := lineup + Vector3(0.0, 0.0, 30.0)
	var wolf := fauna.spawn(ContentRegistry.get_def("fauna", &"wolf"), 1.0, hunt_at)
	var rabbit := fauna.spawn(ContentRegistry.get_def("fauna", &"rabbit"), 1.0, hunt_at + Vector3(12.0, 0.0, 0.0))
	var items_before := w.items.items.size()
	var killed := false
	for i in 40 * 4:
		await wait_seconds(0.25)
		if fauna.sim.get_creature(rabbit.id) == null:
			killed = true
			break
	note("wolf_state", wolf.state_name())
	check(killed, "The wolf should catch and kill the rabbit within 40 s")
	var corpse: FoodItem = null
	for item: FoodItem in w.items.items.values():
		if item.fauna == &"rabbit":
			corpse = item
	check(w.items.items.size() == items_before + 1 and corpse != null, "The rabbit leaves a corpse")
	if corpse != null:
		# A rabbit is a mouthful (3 food): watch for the wolf at it.
		var ate := false
		for i in 40:
			await wait_seconds(0.1)
			ate = ate or wolf.state == Creature.State.EAT
		check(ate, "The wolf eats the corpse (%s)" % wolf.state_name())
		check(corpse.left < 1.0, "The corpse gets smaller as the wolf eats (%.2f)" % corpse.left)
	DebugConsole.execute("killall")

	# Fish in deep water.
	var water := w.shape.find_water(Vector2(origin.x, origin.z), 6.0)
	check(water != Vector2.INF, "There should be deep water near the spawn")
	var fish_def := ContentRegistry.get_def("fauna", &"fish") as FaunaDef
	var school: Array[Creature] = []
	for i in 6:
		school.append(fauna.spawn(fish_def, 1.0, Vector3(water.x + i, -2.0, water.y)))
	await wait_seconds(5.0)
	var ok := true
	for f in school:
		var depth := w.shape.water_depth_at(f.position.x, f.position.z)
		if depth < CreatureMotion.FISH_MIN_WATER - 0.01 or f.position.y > TerrainShape.SEA_LEVEL:
			ok = false
			note("bad_fish", [f.position, depth])
	check(ok, "Fish stay in deep water under the surface")
	cam = camera()
	cam.global_position = Vector3(water.x + 3.0, -1.0, water.y + 8.0)
	cam.look_at(school[0].position)
	cam.sync_look()
	await wait_seconds(1.0)
	check(DebugConsole.execute("fauna").contains("fish"), "The fauna command counts the fish")

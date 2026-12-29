extends Scenario
## Phase 6: a dragon eats from a berry bush (held F) until it is bare; the
## bush grows back over time.
const TAGS := ["world"]


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var player: NetPlayer = session.players[multiplayer.get_unique_id()]
	var w := world()
	check(await wait_for_landing(60.0), "The dragon should land after spawning")

	# A berry bush in the nearest forest.
	var forest := w.biomes.find(w.shape, &"forest", Vector2(d.global_position.x, d.global_position.z))
	check(forest != Vector2.INF, "There should be a forest")
	var bush := {}
	for ring in 12:
		for p in TerrainShape._ring_points(ring):
			var at := forest + Vector2(p) * 16.0
			bush = session.plants.nearest(Vector3(at.x, w.shape.height_at(at.x, at.y), at.y), 10.0)
			if not bush.is_empty() and (bush["def"] as FloraDef).id == &"berry_bush":
				break
			bush = {}
		if not bush.is_empty():
			break
	check(not bush.is_empty(), "There should be a berry bush in the forest")
	if bush.is_empty():
		return
	var base: Vector3 = bush["position"]
	note("bush", base)
	# Stand so the lowered mouth is at the bush.
	var yaw := 0.0
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var reach := d.def.body_length * 0.5 + d.def.neck_length * 0.8
	var stand := base - forward * reach
	session.teleport_local(Vector3(stand.x, w.shape.height_at(stand.x, stand.z) + 1.0, stand.z))
	d.motion.yaw = yaw
	d.rotation.y = yaw
	d.input.look_yaw = yaw
	main().dragon_camera.yaw = yaw + 0.6
	check(await wait_for_landing(30.0), "The dragon should stand by the bush")
	note("mouth_to_bush", Vector2(d.mouth().x - base.x, d.mouth().z - base.z).length())
	await wait_frames(30)
	await screenshot("bush")

	DebugConsole.execute("setvital food 20")
	DebugConsole.execute("setvital water 20")
	d.input.eat = true
	await wait_seconds(0.5)
	await screenshot("eating")
	check(player.last_feed == "plant:berry_bush", "The dragon should eat from the bush (%s)" % player.last_feed)
	await wait_seconds(2.0)
	d.input.eat = false
	var berries := FoodDef.load_by_id(&"berries")
	var def: FloraDef = bush["def"]
	note("food_after", d.vitals.food.value)
	check(d.vitals.food.value > 20.0 + berries.food * def.servings * 0.9, "A whole bush gives its servings of berries (%.1f)" % d.vitals.food.value)
	check(d.vitals.water.value > 20.0 + berries.water * def.servings * 0.8, "Berries give some water too (%.1f)" % d.vitals.water.value)
	var food_bare := d.vitals.food.value
	d.input.eat = true
	await wait_seconds(1.0)
	d.input.eat = false
	check(player.last_feed == "plant:berry_bush:bare", "The eaten bush is bare (%s)" % player.last_feed)
	check(d.vitals.food.value <= food_bare, "A bare bush gives nothing")
	check(session.harvest.eaten_count() == 1, "One plant is recorded as eaten")
	var now := session.server_seconds()
	var left_now := session.harvest.left(bush["key"], def, now)
	var left_later := session.harvest.left(bush["key"], def, now + def.regrow_seconds * 0.5)
	note("left_now_later", [left_now, left_later, now, Engine.physics_ticks_per_second])
	check(left_now < PlantHarvest.MIN_SERVINGS, "The bush is still bare (%.2f)" % left_now)
	check(absf(left_later - left_now - def.servings * 0.5) < 0.05, "It grows back over time (%.2f)" % left_later)

class_name AbilityScenario
extends Scenario
## Helpers for the ability scenarios (tests/scenarios/ability_*.gd): put an
## animal or a corpse in front of the dragon, aim the head at it, breathe
## for a while, find an edible plant.


func session() -> Session:
	return main().session


func player() -> NetPlayer:
	return session().players[multiplayer.get_unique_id()]


func fauna_def(id: StringName) -> FaunaDef:
	return ContentRegistry.get_def("fauna", id) as FaunaDef


## A point on the ground `dist` m in front of the dragon.
func ahead(dist: float) -> Vector3:
	var d := dragon()
	var p := d.global_position + d.motion.forward() * dist
	return Vector3(p.x, world().shape.height_at(p.x, p.z), p.z)


## Turns the head (look direction) toward `target`.
func aim_at(target: Vector3) -> void:
	var d := dragon()
	var mouth := AbilityRules.mouth(d.def, d.global_position, d.motion.yaw)
	var dir := (target - mouth).normalized()
	d.input.look_yaw = atan2(-dir.x, -dir.z)
	d.input.look_pitch = asin(clampf(dir.y, -1.0, 1.0))


## Holds the ability key for `seconds`.
func breathe(seconds: float) -> void:
	var d := dragon()
	d.input.ability = true
	await wait_seconds(seconds)
	d.input.ability = false
	await wait_physics_frames(2)


## Breathes at an animal standing still (fauna paused); returns the health
## it lost.
func breathe_at(c: Creature, seconds: float) -> float:
	var before := c.health
	aim_at(CombatRules.centre(c))
	await breathe(seconds)
	return before - c.health


## The nearest edible plant of `flora_id` in the nearest `biome`, or {}.
func find_plant(biome: StringName, flora_id: StringName) -> Dictionary:
	var w := world()
	var d := dragon()
	var area := w.biomes.find(w.shape, biome, Vector2(d.global_position.x, d.global_position.z))
	if area == Vector2.INF:
		return {}
	for ring in 30:
		for p in TerrainShape._ring_points(ring):
			var at := area + Vector2(p) * 16.0
			var plant := session().plants.nearest(Vector3(at.x, w.shape.height_at(at.x, at.y), at.y), 10.0)
			if not plant.is_empty() and (plant["def"] as FloraDef).id == flora_id:
				return plant
	return {}


## Stands the dragon `dist` m from `base`, facing it. True once landed.
func stand_facing(base: Vector3, dist: float) -> bool:
	var d := dragon()
	var yaw := 0.0
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var stand := base - forward * dist
	session().teleport_local(Vector3(stand.x, world().shape.height_at(stand.x, stand.z) + 1.0, stand.z))
	d.motion.yaw = yaw
	d.rotation.y = yaw
	d.input.look_yaw = yaw
	return await wait_for_landing(30.0)


## Puts the camera beside the dragon for a picture.
func look_from_side() -> void:
	var d := dragon()
	main().dragon_camera.yaw = d.motion.yaw + PI * 0.5
	await wait_frames(3)


## Moves the dragon 30 m aside, puts a whole portion of `food_id` at the mouth and eats it for `seconds`
## starting with an almost empty ability bar; returns the energy gained.
func eat_item_energy(food_id: StringName, seconds: float) -> float:
	var d := dragon()
	# Away from any pit or crater the dragon may slide in.
	var side := d.global_position + Vector3(cos(d.motion.yaw), 0.0, -sin(d.motion.yaw)) * 30.0
	session().teleport_local(Vector3(side.x, world().shape.height_at(side.x, side.z) + 1.0, side.z))
	await wait_for_landing(20.0)
	await wait_physics_frames(10)
	d.vitals.food.value = 30.0
	d.vitals.energy.value = 5.0
	var item := session().spawn_food(FoodDef.load_by_id(food_id), d.mouth())
	d.input.eat = true
	await wait_seconds(seconds)
	note("%s_feed" % food_id, [player().last_feed, d.motion.mode, item.left])
	d.input.eat = false
	await wait_physics_frames(2)
	if world().items.items.has(item.id):
		session().remove_food(item.id)
	return d.vitals.energy.value - 5.0


## Stands at the nearest `flora_id` in `biome` and eats it bare with an
## almost empty bar; returns the energy gained, or -1 if no plant was found.
func eat_plant_energy(biome: StringName, flora_id: StringName, seconds: float) -> float:
	var plant := find_plant(biome, flora_id)
	check(not plant.is_empty(), "There is a %s in the %s" % [flora_id, biome])
	if plant.is_empty():
		return -1.0
	var d := dragon()
	check(await stand_facing(plant["position"], d.def.body_length * 0.5 + d.def.neck_length * 0.8), "The dragon stands at the %s" % flora_id)
	d.vitals.food.value = 30.0
	d.vitals.energy.value = 5.0
	d.input.eat = true
	await wait_seconds(seconds)
	d.input.eat = false
	await wait_physics_frames(2)
	note("%s_feed" % flora_id, player().last_feed)
	if not is_headless():
		await look_from_side()
		await screenshot(String(flora_id))
	return d.vitals.energy.value - 5.0


## Checks that a species' recharge foods fill its bar: a portion of its
## animal's meat and one of its plants eaten bare.
func check_recharge(meat: StringName, biome: StringName, flora_id: StringName) -> void:
	var d := dragon()
	var gained := await eat_item_energy(meat, 2.0)
	note("energy_from_%s" % meat, gained)
	check(gained > 20.0, "%s refills the bar (+%.1f in 2 s)" % [meat, gained])
	var pdef := ContentRegistry.get_def("flora", flora_id) as FloraDef
	var whole := pdef.servings * d.def.energy_per_portion(pdef.food)
	var from_plant := await eat_plant_energy(biome, flora_id, 2.5)
	note("energy_from_%s" % flora_id, from_plant)
	check(from_plant > whole * 0.85 and from_plant <= whole + 1.0, "A %s eaten bare gives %.0f energy (+%.1f)" % [flora_id, whole, from_plant])
	await check_same_type()


## Eats a dead dragon of its own species (`dragoncorpse`): the bar fills
## fast (`same_type_energy`); a dead dragon of another species gives food only.
func check_same_type() -> void:
	var d := dragon()
	var other: StringName = &"water" if d.def.id != &"water" else &"fire"
	for type: StringName in [d.def.id, other]:
		# Dry land, away from any pit, crater or water.
		var land := world().shape.find_land(Vector2(d.global_position.x, d.global_position.z) + Vector2(40.0, 25.0))
		session().teleport_local(Vector3(land.x, world().shape.height_at(land.x, land.y) + 1.0, land.y))
		await wait_for_landing(20.0)
		await wait_physics_frames(10)
		d.vitals.food.value = 30.0
		d.vitals.energy.value = 5.0
		note("dragoncorpse_%s" % type, DebugConsole.execute("dragoncorpse %s" % type))
		var item: FoodItem = null
		for it: FoodItem in world().items.items.values():
			if it.dragon_type == type and (item == null or it.id > item.id):
				item = it
		check(item != null, "dragoncorpse %s puts a dead dragon down" % type)
		if item == null:
			continue
		if not is_headless() and type == d.def.id:
			await look_from_side()
			await screenshot("dragon_corpse")
		var food_before := d.vitals.food.value
		d.input.eat = true
		await wait_seconds(2.0)
		d.input.eat = false
		await wait_physics_frames(2)
		var gained := d.vitals.energy.value - 5.0
		note("energy_from_%s_corpse" % type, [gained, player().last_feed, item.left, d.mouth().distance_to(item.position), item.reach_extra(), DragonMode.NAMES[d.motion.mode]])
		check(d.vitals.food.value > food_before + 10.0, "A dead %s dragon is eaten (%s, food +%.1f)" % [type, player().last_feed, d.vitals.food.value - food_before])
		if type == d.def.id:
			check(gained > 35.0, "Its own species fills the bar fast (+%.1f in 2 s)" % gained)
		else:
			check(gained < 2.0, "Another species gives no energy (+%.1f)" % gained)
		session().remove_food(item.id)

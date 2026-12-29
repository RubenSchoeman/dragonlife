extends AbilityScenario
## Phase 9 task 3: a wild dragon hunts, eats and drinks. Fed, it takes no
## notice of a deer; hungry, it goes after it, kills it with claw and teeth
## (the players' rules) and eats the body where it lies; it eats its fill
## of a dead dragon it finds; thirsty, it flies to the nearest water,
## drinks and comes home. Screenshots: eating, drinking.
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []


func timeout_seconds() -> float:
	return 900.0


func run() -> void:
	var d := dragon()
	var s := session()
	var service := s.wild
	# Not about how it takes other dragons (scenario wild_aggression is).
	service.aggressive = false
	var shape := world().shape
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	DebugConsole.execute("creative on")

	# A lair on dry ground some way in from the nearest water.
	var start := d.global_position
	var coast := shape.find_water(Vector2(start.x, start.z), 1.0, false, 3000.0, 32.0)
	check(coast != Vector2.INF, "There is water within 3 km of the start")
	if coast == Vector2.INF:
		return
	var inland := (Vector2(start.x, start.z) - coast).normalized()
	if inland == Vector2.ZERO:
		inland = Vector2.RIGHT
	var lair := Vector3.INF
	var toward := inland
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.4, -2.4, PI]:
		inland = toward.rotated(turn)
		for r: float in [160.0, 200.0, 240.0, 280.0, 320.0, 360.0]:
			var p := coast + inland * r
			var far := p + inland * 100.0
			if shape.height_at(p.x, p.y) > 4.0 and shape.height_at(far.x, far.y) > 4.0 and shape.slope_at(p.x, p.y, shape.height_at(p.x, p.y)) < 0.3:
				lair = Vector3(p.x, shape.height_at(p.x, p.y), p.y)
				break
		if lair != Vector3.INF:
			break
	check(lair != Vector3.INF, "Dry ground lies behind the shore")
	if lair == Vector3.INF:
		return
	var out := Vector3(inland.x, 0.0, inland.y)
	var side := Vector3(-inland.y, 0.0, inland.x)
	note("lair", lair)
	_go(lair + side * 25.0)
	check(await wait_for_landing(60.0), "The player lands beside the lair")
	var w := service.spawn_at(DragonDef.load_by_id(&"earth"), GrowthRules.adult(GrowthRules.stages()), lair)
	var wd := w.dragon
	var brain := w.brain
	brain.hunger = 0.0
	brain.thirst = 0.0
	brain.hours_to_patrol = 1000.0

	# It learns where the nearest water is.
	await wait_seconds(1.0)
	check(w.water_scanned == WildDragonService.WATER_DIRECTIONS and w.water != Vector3.INF, "It knows its drinking place (%s)" % w.water)
	note("water_from_lair", Territories.flat(w.water, lair))
	check(Territories.flat(w.water, lair) < 420.0 and shape.water_depth_at(w.water.x, w.water.z) > 0.0, "in the shallows of the nearest water (%.0f m from the lair, %.2f m deep)" % [
			Territories.flat(w.water, lair), shape.water_depth_at(w.water.x, w.water.z)])

	# Fed, it takes no notice of a deer.
	var deer_def := fauna_def(&"deer")
	var deer := s.fauna.spawn(deer_def, 1.0, _ground(lair + out * 90.0))
	var deer_id := deer.id
	await wait_seconds(1.5)
	check(brain.state == WildBrain.State.REST and w.prey_id == 0, "Fed, it takes no notice of a deer (%s)" % brain.state_name())

	# Hungry, it hunts it down.
	var said := DebugConsole.execute("wild hungry")
	check(said.contains("hungry now"), "wild hungry (%s)" % said)
	check(await _until(func() -> bool: return brain.state == WildBrain.State.HUNT and w.prey_id == deer_id, 2.0), "Hungry, it goes after the deer (%s)" % brain.state_name())
	var t0 := game_msec()
	var flew := [false]
	var killed := await _until(func() -> bool:
		flew[0] = flew[0] or wd.motion.mode == DragonMode.AIR
		return s.fauna.sim.get_creature(deer_id) == null, WildBrain.HUNT_SECONDS + 5.0)
	note("hunt_seconds", (game_msec() - t0) / 1000.0)
	note("hunt_claws", w.npc.claws)
	note("hunt_bites", w.npc.bites)
	note("hunt_flew", flew[0])
	check(killed and w.npc.kills == 1, "It kills the deer (%d claw strikes, %d bites, %d kills; %s)" % [w.npc.claws, w.npc.bites, w.npc.kills, brain.state_name()])
	check(w.npc.claws + w.npc.bites >= 2, "with more than one strike (a deer has 50 health)")
	if not killed:
		return
	var body := _corpse(&"deer")
	check(body != null and w.food_id == body.id, "The body lies there and is its meal")
	note("kill_from_lair", Territories.flat(wd.global_position, lair))

	# It eats the body where it lies.
	var eating := await _until(func() -> bool: return brain.state == WildBrain.State.EAT and wd.eating, 25.0)
	check(eating, "It lowers its head to the body (%s)" % brain.state_name())
	if not eating:
		note("stuck", "dragon %s yaw %.2f mode %d, mouth %s, body %s, food_id %d, target %s" % [wd.global_position, wd.motion.yaw, wd.motion.mode, wd.mouth(),
				body.position if body != null else Vector3.INF, w.food_id, brain.target])
		return
	if body != null:
		check(Territories.flat(body.position, wd.mouth()) < FeedRules.FOOD_REACH + 0.5, "with its mouth at it (%.1f m)" % Territories.flat(body.position, wd.mouth()))
	await wait_physics_frames(20)
	check(body == null or body.left < 1.0, "The body shrinks as it eats")
	check(await _until(func() -> bool: return brain.meals == 1, 30.0), "It finishes its meal (%s)" % brain.state_name())
	note("hunger_after_deer", brain.hunger)
	note("eaten", w.eaten)
	check(_corpse(&"deer") == null, "The deer is eaten up")
	# A deer is a small meal since the owner request of 2026-11-24.
	check(w.eaten > 15.0 and brain.hunger < 0.9, "It ate %.0f food and is less hungry (hunger %.2f)" % [w.eaten, brain.hunger])
	check(await _until(func() -> bool: return brain.state == WildBrain.State.REST, 120.0), "Then it goes home (%s)" % brain.state_name())
	check(Territories.flat(wd.global_position, lair) < WildBrain.LAIR_ARRIVE + 0.5 and wd.motion.mode != DragonMode.AIR, "and stands at its lair again")

	# A dead dragon it finds: it eats its fill.
	var dead := s.make_dragon_corpse(DragonDef.load_by_id(&"fire"), _ground(lair + out * 45.0 + side * 20.0))
	brain.hunger = 0.7
	check(await _until(func() -> bool: return brain.state == WildBrain.State.EAT and w.food_id == dead.id, 2.0), "Hungry, it goes to a dead dragon lying near (%s)" % brain.state_name())
	check(await _until(func() -> bool: return wd.eating, 40.0), "and eats of it")
	if not is_headless():
		_go(wd.global_position + side * 16.0)
		await wait_for_landing(20.0)
		await _shot("eating", wd)
	check(await _until(func() -> bool: return brain.meals == 2, 30.0), "until it has had enough (%s)" % brain.state_name())
	note("dead_dragon_left", dead.left)
	check(world().items.items.has(dead.id) and dead.left < 0.9 and dead.left > 0.5, "It ate its fill, not the whole body (%.2f left)" % dead.left)
	check(brain.hunger < 0.1, "and is full (hunger %.2f)" % brain.hunger)
	s.remove_food(dead.id)

	# Thirsty, it goes to the water, drinks and comes home.
	said = DebugConsole.execute("wild thirsty")
	check(await _until(func() -> bool: return brain.state == WildBrain.State.TO_WATER, 2.0), "Thirsty, it sets off for the water (%s; %s)" % [brain.state_name(), said])
	t0 = game_msec()
	var at_water := await _until(func() -> bool: return brain.state == WildBrain.State.DRINK and wd.eating, WildBrain.WATER_TRIP_SECONDS)
	note("to_water_seconds", (game_msec() - t0) / 1000.0)
	check(at_water, "It gets there and lowers its head (%s)" % brain.state_name())
	var mouth := wd.mouth()
	check(FeedRules.can_drink(mouth, shape.water_depth_at(mouth.x, mouth.z)), "with its mouth at the water (%.2f m deep there)" % shape.water_depth_at(mouth.x, mouth.z))
	check(Territories.flat(wd.global_position, w.water) < WildBrain.WATER_ARRIVE + 0.5, "at its drinking place")
	if not is_headless():
		brain.thirst = 1.0
		_go(wd.global_position - Vector3(inland.x, 0.0, inland.y) * -14.0 + side * 12.0)
		await wait_seconds(1.0)
		await _shot("drinking", wd)
	check(await _until(func() -> bool: return brain.drinks == 1, 20.0), "It drinks until it has had enough (thirst %.2f)" % brain.thirst)
	check(brain.thirst < 0.1, "and is not thirsty any more")
	_go(lair + side * 25.0)
	check(await _until(func() -> bool: return brain.state == WildBrain.State.REST, WildBrain.WATER_TRIP_SECONDS), "Then it flies home (%s)" % brain.state_name())
	check(Territories.flat(wd.global_position, lair) < WildBrain.LAIR_ARRIVE + 0.5, "to its lair (%.1f m off)" % Territories.flat(wd.global_position, lair))
	check(brain.patrols == 0, "None of it counted as a round of its territory")
	said = DebugConsole.execute("wild")
	note("wild_command", said)
	check(said.contains("hunger") and said.contains("1 hunts, 1 kills, 2 meals, 1 drinks"), "wild shows what it did")
	check(not wd.vitals.dead and not d.vitals.dead, "Nobody was hurt")
	service.clear()


## Puts the player's dragon just over the ground (or the water) at `at`.
func _go(at: Vector3) -> void:
	var h := maxf(world().shape.height_at(at.x, at.z), TerrainShape.SEA_LEVEL)
	session().teleport_local(Vector3(at.x, h + 1.5, at.z))


func _ground(at: Vector3) -> Vector3:
	return Vector3(at.x, world().shape.height_at(at.x, at.z), at.z)


func _corpse(fauna_id: StringName) -> FoodItem:
	for item: FoodItem in world().items.items.values():
		if item.fauna == fauna_id:
			return item
	return null


## Waits until `done` returns true; false after `seconds`.
func _until(done: Callable, seconds: float) -> bool:
	var deadline := game_msec() + int(seconds * 1000.0)
	while game_msec() < deadline:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()


## The camera looks past the player's dragon at `at`.
func _shot(label: String, at: Dragon) -> void:
	var d := dragon()
	var to := at.global_position - d.global_position
	main().dragon_camera.yaw = atan2(-to.x, -to.z) + 0.35
	main().dragon_camera.pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()) - 0.1, -0.3, 0.2)
	await wait_seconds(0.8)

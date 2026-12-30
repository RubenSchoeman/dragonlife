extends Scenario
## Phase 8 task 5: the start of a life, played through. A new player is an
## egg in its species' nest; its mother comes and guards it; it hatches; she
## fetches food and the hatchling eats its share; at a high time scale it
## grows into a juvenile, still alive and still fed, and flies for the
## first time. Screenshots: hatchling_fed, juvenile.
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []

const START_STAGE := &"egg"
## Growing from hatchling to juvenile (1.9 days) takes 19 s at this scale.
const TIME_SCALE := 120.0


func timeout_seconds() -> float:
	return 360.0


func wants_mother() -> bool:
	return true


func run() -> void:
	var d := dragon()
	var session := main().session
	var service := session.mothers
	var clock := session.world.clock
	var nest := world().nests.ground_of(d.species)
	check(nest != Vector3.INF, "The %s species has a nest" % d.species.id)
	if nest == Vector3.INF:
		return

	# Egg: in the nest, mother on her way, nothing drains.
	check(d.is_egg() and d.age_days < 0.01, "A new life starts as an egg (%s, day %.3f)" % [d.stage.id, d.age_days])
	check(_flat(d.global_position, nest) < 0.5, "in its species' nest (%.1f m from the middle)" % _flat(d.global_position, nest))
	note("hatch_seconds_at_normal_speed", session.hatch_seconds_left(d))
	check(await _until(func() -> bool: return service.mother_of(d.species.id) != null, 5.0), "Its mother comes")
	var m := service.mother_of(d.species.id)
	if m == null:
		return
	check(await _until(func() -> bool: return m.brain.state == MotherBrain.State.GUARD, 90.0), "and guards the egg (%s)" % m.brain.state_name())
	check(d.vitals.food.is_full() and d.vitals.water.is_full(), "An egg does not get hungry")
	check(m.deliveries == 0, "and is not fed")

	# Hatch.
	clock.time_scale = 60.0
	await _until(func() -> bool: return not d.is_egg(), 8.0)
	clock.time_scale = 1.0
	check(d.stage.id == &"hatchling", "The egg hatches (%s)" % d.stage.id)
	check(d.stage.starts_in_nest and d.stage.flight_cost > 1.0 and d.stage.mother_feeds, "A hatchling lives in the nest, tires fast in the air and is fed")
	check(await wait_for_landing(10.0), "It stands in the nest")
	note("hatchling", DebugConsole.execute("age"))

	# The mother fetches food; the hatchling eats its share.
	var t0 := game_msec()
	check(await _until(func() -> bool: return m.deliveries > 0, 150.0), "Its mother brings food (%s)" % m.brain.state_name())
	note("first_food_seconds", (game_msec() - t0) / 1000.0)
	var food := _food_at(nest, d.species.mother_food)
	check(food != null, "The food (%s) lies in the nest" % d.species.mother_food)
	if food == null:
		return
	check(is_equal_approx(food.portions, d.stage.mother_portions), "a hatchling's share (%.2f portions)" % food.portions)
	# (Hunger does not run faster with the time scale: make it hungry.)
	DebugConsole.execute("setvital food 3")
	var before := d.vitals.food.value
	await _walk_to(d, food)
	d.input.eat = true
	t0 = game_msec()
	await _until(func() -> bool: return not world().items.items.has(food.id), 10.0)
	var eat_seconds := (game_msec() - t0) / 1000.0
	d.input.clear()
	var gained := d.vitals.food.value - before
	note("eat_seconds", eat_seconds)
	note("food_gained", gained)
	note("food_bar", d.vitals.food.max_value)
	check(not world().items.items.has(food.id), "The hatchling eats all of it")
	check(gained > food.def.food * food.portions - 1.0, "and gets its food (%.1f of a bar of %.0f)" % [gained, d.vitals.food.max_value])
	check(eat_seconds < 5.0, "in a few seconds (%.1f s)" % eat_seconds)
	check(d.vitals.food.fraction() > 0.6, "One share nearly fills a hungry hatchling (%.0f %%)" % (d.vitals.food.fraction() * 100.0))
	await _shot("hatchling_fed", m.dragon)

	# Grow up at a high time scale: a juvenile, alive, still its mother's.
	var trips := m.deliveries
	clock.time_scale = TIME_SCALE
	t0 = game_msec()
	var grown := await _until(func() -> bool: return d.stage.id != &"hatchling", 40.0)
	clock.time_scale = 1.0
	note("grow_seconds", (game_msec() - t0) / 1000.0)
	note("juvenile", DebugConsole.execute("age"))
	check(grown and d.stage.id == &"juvenile", "The hatchling grows into a juvenile (%s, day %.2f)" % [d.stage.id, d.age_days])
	check(not d.is_dead() and d.vitals.health.fraction() > 0.99, "alive and well (health %.0f %%)" % (d.vitals.health.fraction() * 100.0))
	check(d.vitals.food.fraction() > 0.5, "not starved on the way (food %.0f %%)" % (d.vitals.food.fraction() * 100.0))
	check(d.size() > 0.45, "bigger (size %.2f)" % d.size())
	check(service.mother_of(d.species.id) == m and m.brain.state != MotherBrain.State.LEAVE, "Its mother stays for a juvenile (%s)" % m.brain.state_name())
	var needs := service.needs_of(d.species.id)
	check(is_equal_approx(needs["portions"], d.stage.mother_portions) and d.stage.mother_portions > 0.5,
			"and brings it a bigger share (%.1f portions)" % needs["portions"])
	note("deliveries_while_growing", m.deliveries - trips)
	note("mother", DebugConsole.execute("mother"))

	# First flight.
	check(d.stage.can_fly, "A juvenile can fly")
	d.input.look_yaw = d.motion.yaw
	d.input.move = Vector2(0.0, 1.0)
	d.input.flap = true
	check(await _until(func() -> bool: return d.motion.mode == DragonMode.AIR, 5.0), "It takes off (%s)" % DragonMode.NAMES[d.motion.mode])
	await wait_seconds(2.5)
	var height := d.global_position.y - world().shape.height_at(d.global_position.x, d.global_position.z)
	note("flight_height", height)
	check(height > 3.0, "and climbs (%.1f m up)" % height)
	await _shot("juvenile", d)
	d.input.flap = false
	d.input.move = Vector2(0.0, -1.0)
	check(await wait_for_landing(30.0), "and lands again")
	d.input.clear()
	check(not d.is_dead(), "still alive")


## The mother's food lying within the nest ring, or null.
func _food_at(nest: Vector3, food_id: StringName) -> FoodItem:
	for item: FoodItem in world().items.items.values():
		if item.def.id == food_id and item.carried_by == 0 and _flat(item.position, nest) < NestModel.RING_OUTER:
			return item
	return null


## Walks the dragon until its mouth reaches `food` (20 s at most).
func _walk_to(d: Dragon, food: FoodItem) -> void:
	var t0 := game_msec()
	while game_msec() - t0 < 20000 and world().items.items.has(food.id) and d.mouth().distance_to(food.position) > FeedRules.FOOD_REACH * 0.7:
		await get_tree().physics_frame
		var to := food.position - d.global_position
		d.input.look_yaw = atan2(-to.x, -to.z)
		d.input.move = Vector2(0.0, 1.0)
	d.input.clear()


## Waits until `done` returns true; false after `seconds`.
func _until(done: Callable, seconds: float) -> bool:
	var deadline := game_msec() + int(seconds * 1000.0)
	while game_msec() < deadline:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## The camera looks past the player's dragon at `at` (or ahead when `at` is
## the player's own dragon).
func _shot(label: String, at: Dragon) -> void:
	if is_headless():
		return
	var d := dragon()
	if at != d:
		var to := at.global_position - d.global_position
		main().dragon_camera.yaw = atan2(-to.x, -to.z)
	main().dragon_camera.pitch = -0.2
	await wait_seconds(0.8)

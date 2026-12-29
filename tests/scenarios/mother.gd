extends Scenario
## Phase 8 task 4: the mother. A new egg's mother flies in and guards the
## nest; when the egg hatches she fetches food and lays it in the nest, the
## hatchling eats it; she drives off a wolf; when her young one is grown she
## leaves, and a new egg brings a mother back.
## Screenshots: guard, food, wolf.
const TAGS := ["world"]

const START_STAGE := &"egg"


func timeout_seconds() -> float:
	return 420.0


func wants_mother() -> bool:
	return true


func run() -> void:
	var d := dragon()
	var session := main().session
	var service := session.mothers
	var nest := world().nests.ground_of(d.species)
	check(nest != Vector3.INF, "The %s species has a nest" % d.species.id)
	check(d.is_egg(), "The player starts as an egg (%s)" % d.stage.id)
	if nest == Vector3.INF:
		return

	# She flies in from out of sight.
	check(await _until(func() -> bool: return service.mother_of(d.species.id) != null, 5.0), "A mother comes for the egg")
	var m := service.mother_of(d.species.id)
	if m == null:
		return
	var md := m.dragon
	var mother_id := md.net_id
	check(md.owner_peer == 0 and md.player_name == MotherService.NAME, "She is nobody's dragon (owner %d, %s)" % [md.owner_peer, md.player_name])
	check(md.species.id == d.species.id and md.stage.id == &"adult", "an adult of the egg's species (%s %s)" % [md.species.id, md.stage.id])
	check(session.dragons.get(md.net_id) == md, "known to the session like any dragon")
	check(_flat(md.global_position, nest) > 200.0, "She starts far away (%.0f m)" % _flat(md.global_position, nest))
	check(md.motion.mode == DragonMode.AIR and md.motion.flapping, "flying")
	var t0 := Time.get_ticks_msec()
	check(await _until(func() -> bool: return m.brain.state == MotherBrain.State.GUARD, 60.0), "She lands and guards (%s)" % m.brain.state_name())
	note("arrive_seconds", (Time.get_ticks_msec() - t0) / 1000.0)
	check(md.motion.mode == DragonMode.GROUND, "on the ground (%s)" % DragonMode.NAMES[md.motion.mode])
	check(_flat(md.global_position, nest) < MotherBrain.POST_DISTANCE + 2.0, "beside the nest (%.1f m)" % _flat(md.global_position, nest))
	var ground := world().shape.height_at(md.global_position.x, md.global_position.z)
	check(absf(md.global_position.y - ground) < 0.3, "standing on the ground (%.2f m off)" % (md.global_position.y - ground))
	check(await wait_for_landing(60.0), "The egg rests in the nest")
	await _shot("guard", md)
	await wait_seconds(2.0)
	check(m.brain.state == MotherBrain.State.GUARD and m.deliveries == 0, "An egg does not eat: she stays (%s)" % m.brain.state_name())
	var said := DebugConsole.execute("mother")
	note("mother_command", said)
	check(said.begins_with("%s mother" % d.species.id) and said.contains("guarding"), "mother says what she is doing")

	# Hatch: she goes for food.
	session.world.clock.time_scale = 60.0
	await _until(func() -> bool: return not d.is_egg(), 8.0)
	session.world.clock.time_scale = 1.0
	check(d.stage.id == &"hatchling", "The egg hatches (%s)" % d.stage.id)
	check(await _until(func() -> bool: return m.brain.state == MotherBrain.State.FORAGE_OUT, 5.0), "She flies out for food (%s)" % m.brain.state_name())
	t0 = Time.get_ticks_msec()
	var furthest := [0.0]
	var seen_carrying := [false]
	var delivered := await _until(func() -> bool:
		furthest[0] = maxf(furthest[0], _flat(md.global_position, nest))
		if m.item_id != 0 and world().items.carried_by(md.net_id) != null:
			seen_carrying[0] = true
		return m.deliveries > 0, 120.0)
	note("forage_seconds", (Time.get_ticks_msec() - t0) / 1000.0)
	note("forage_furthest", furthest[0])
	check(delivered, "She brings food back (%s)" % m.brain.state_name())
	check(main().session.cues.count(&"mother_call") >= 1, "and calls (%s)" % [main().session.cues.played])
	check(furthest[0] > 200.0, "from far away (%.0f m)" % furthest[0])
	check(seen_carrying[0], "carried in her mouth")
	var food: FoodItem = null
	for item: FoodItem in world().items.items.values():
		if item.def.id == d.species.mother_food and item.carried_by == 0:
			food = item
	check(food != null, "The food (%s) lies there" % d.species.mother_food)
	if food == null:
		return
	note("food_from_nest", _flat(food.position, nest))
	note("food_portions", food.portions)
	check(_flat(food.position, nest) < NestModel.RING_OUTER, "in the nest (%.1f m from the middle)" % _flat(food.position, nest))
	check(is_equal_approx(food.portions, d.stage.mother_portions), "a hatchling's share (%.2f portions)" % food.portions)
	await wait_seconds(1.0)
	check(m.brain.state == MotherBrain.State.GUARD, "She guards again (%s)" % m.brain.state_name())
	await _shot("food", md)

	# The hatchling walks to it and eats.
	DebugConsole.execute("setvital food 3")
	var before := d.vitals.food.value
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 20000 and world().items.items.has(food.id) and d.mouth().distance_to(food.position) > FeedRules.FOOD_REACH * 0.7:
		await get_tree().physics_frame
		var to := food.position - d.global_position
		d.input.look_yaw = atan2(-to.x, -to.z)
		d.input.move = Vector2(0.0, 1.0)
	d.input.clear()
	d.input.eat = true
	await wait_seconds(5.0)
	d.input.clear()
	note("ate", d.vitals.food.value - before)
	check(d.vitals.food.value > before + 8.0, "The hatchling eats its mother's food (food %.1f -> %.1f)" % [before, d.vitals.food.value])

	# A wolf comes near the nest: she drives it off.
	DebugConsole.execute("creative on")  # the wolf goes for the hatchling too
	var out := (nest - m.brain.post).normalized()
	var wolf := session.fauna.spawn(ContentRegistry.get_def("fauna", &"wolf") as FaunaDef, 1.0, nest + out * 16.0)
	var wolf_id := wolf.id
	check(await _until(func() -> bool: return m.brain.state == MotherBrain.State.CHASE, 3.0), "She goes for a wolf near the nest (%s)" % m.brain.state_name())
	if not is_headless():
		await wait_seconds(0.7)
		await _shot("wolf", md)
	var gone := await _until(func() -> bool:
		var c := session.fauna.sim.get_creature(wolf_id)
		return c == null or _flat(c.position, nest) > MotherService.GUARD_RANGE, 30.0)
	note("claws", m.npc.claws)
	note("kills", m.npc.kills)
	check(gone, "The wolf is killed or driven off")
	check(m.npc.claws > 0 or session.fauna.sim.get_creature(wolf_id) != null, "by her claws (%d strikes, %d kills)" % [m.npc.claws, m.npc.kills])
	session.fauna.remove(wolf_id)
	check(await _until(func() -> bool: return m.brain.state == MotherBrain.State.GUARD, 30.0), "and she goes back to her post (%s)" % m.brain.state_name())
	DebugConsole.execute("creative off")

	# Grown up: she leaves.
	DebugConsole.execute("grow adolescent")
	check(not d.stage.mother_feeds, "An adolescent is not fed")
	check(await _until(func() -> bool: return m.brain.state == MotherBrain.State.LEAVE, 3.0), "She leaves (%s)" % m.brain.state_name())
	check(await _until(func() -> bool: return service.mother_of(d.species.id) == null, 60.0), "and is gone")
	check(not session.dragons.has(mother_id), "Her dragon is removed")
	check(DebugConsole.execute("mother").begins_with("No mothers"), "mother says there is none")

	# A new egg brings a mother back.
	DebugConsole.execute("egg")
	check(await _until(func() -> bool: return service.mother_of(d.species.id) != null, 5.0), "A new egg brings a mother")
	check(service.arrivals == 2, "the second to come (%d)" % service.arrivals)
	service.enabled = false
	check(service.mothers.is_empty() and session.dragons.size() == 1, "mother off removes her (%d dragons)" % session.dragons.size())


## Waits until `done` returns true; false after `seconds`.
func _until(done: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## The camera looks past the player's dragon at `at`.
func _shot(label: String, at: Dragon) -> void:
	if is_headless():
		return
	var d := dragon()
	var to := at.global_position - d.global_position
	main().dragon_camera.yaw = atan2(-to.x, -to.z)
	main().dragon_camera.pitch = -0.2
	await wait_seconds(0.8)
	await screenshot(label)

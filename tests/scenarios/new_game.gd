extends Scenario
## Phase 8 task 3: the new-game flow. A new player starts as an egg in its
## species' nest (a ring of sticks and stones on flat land in a home biome,
## water near); the hatchling can walk to the water and drink; a death
## leaves the body and starts a new egg in the nest (a dead egg leaves
## nothing). Screenshots: nest_egg, nest_hatchling, nest_new_egg.
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []

const START_STAGE := &"egg"


func timeout_seconds() -> float:
	return 180.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var player: NetPlayer = session.players[multiplayer.get_unique_id()]
	check(session.config.start_stage == &"egg", "The scenario starts new players as eggs (%s)" % session.config.start_stage)
	var nest := world().nests.ground_of(d.species)
	check(nest != Vector3.INF, "The %s species has a nest" % d.species.id)
	if nest == Vector3.INF:
		return
	note("nest", [snappedf(nest.x, 0.1), snappedf(nest.y, 0.1), snappedf(nest.z, 0.1)])
	var nest2 := Vector2(nest.x, nest.z)
	var biome := world().biome_at(nest.x, nest.z)
	check(d.species.home_biomes.has(biome.id), "The nest is in a home biome (%s)" % biome.id)
	var water := NestSites.water_near(world().shape, nest2)
	note("water_distance", water.distance_to(nest2))
	check(water.distance_to(nest2) <= NestSites.WATER_RANGE, "with water near")

	check(d.is_egg() and d.stage.id == &"egg", "A new player is an egg (%s)" % d.stage.id)
	check(d.age_days < 0.01, "aged 0 (%.3f)" % d.age_days)
	check(_flat(d.global_position, nest) < 0.5, "lying in the middle of its species' nest (%.1f m)" % _flat(d.global_position, nest))
	check(await wait_for_landing(60.0), "The egg rests on the ground")
	check(d.vitals.health.is_full(), "and the drop into the nest did not hurt it (%.2f)" % d.vitals.health.value)
	if World.has_visuals():
		var nests := world().get_node_or_null("Nests")
		check(nests != null and nests.get_node_or_null("Nest_%s" % d.species.id) != null, "The nest is drawn")
		if nests != null:
			check(nests.get_child_count() == ContentRegistry.ids(&"dragons").size(), "one nest per species (%d)" % nests.get_child_count())
	await _shot("nest_egg")

	# A sibling joining now would lie beside this egg, not on it.
	var sibling := session.new_life_point(d.species, GrowthRules.egg())
	note("sibling_at", _flat(sibling, nest))
	check(absf(_flat(sibling, nest) - NestSites.EGG_RING) < 0.1, "A sibling's egg lies beside it (%.1f m from the middle)" % _flat(sibling, nest))
	# With --start=adult a new life starts at the spawn point instead.
	var adult_at := session.new_life_point(d.species, GrowthRules.by_id(&"adult"))
	check(_flat(adult_at, nest) > 10.0, "An adult start is not in the nest")

	# Hatch (0.1 day at time scale 60 is 2 s).
	session.world.clock.time_scale = 60.0
	var t0 := game_msec()
	while d.is_egg() and game_msec() - t0 < 8000:
		await get_tree().physics_frame
	session.world.clock.time_scale = 1.0
	check(d.stage.id == &"hatchling", "The egg hatches (%s)" % d.stage.id)
	check(await wait_for_landing(10.0), "The hatchling stands in the nest")
	await _shot("nest_hatchling")

	# Walk to the water and drink.
	DebugConsole.execute("setvital water 10")
	var start_water := d.vitals.water.value
	t0 = game_msec()
	var reached := false
	while game_msec() - t0 < 60000:
		await get_tree().physics_frame
		var m := d.mouth()
		if world().shape.water_depth_at(m.x, m.z) > 0.0 and m.y - TerrainShape.SEA_LEVEL <= FeedRules.DRINK_HEIGHT:
			reached = true
			break
		var to := water - Vector2(d.global_position.x, d.global_position.z)
		d.input.look_yaw = atan2(-to.x, -to.y)
		d.input.move = Vector2(0.0, 1.0)
		d.input.sprint = true
	d.input.clear()
	note("walk_to_water_ms", game_msec() - t0)
	check(reached, "The hatchling walks to the water (%.0f m left)" % Vector2(d.global_position.x, d.global_position.z).distance_to(water))
	d.input.eat = true
	await wait_seconds(3.0)
	d.input.clear()
	note("drank", d.vitals.water.value - start_water)
	check(d.vitals.water.value > start_water + 1.0, "and drinks (water %.1f -> %.1f)" % [start_water, d.vitals.water.value])

	# A dead hatchling leaves its body; the player is a new egg in the nest.
	var dead_at := d.global_position
	note("kill", DebugConsole.execute("kill"))
	check(d.vitals.dead, "kill kills the hatchling")
	t0 = game_msec()
	while d.vitals.dead and game_msec() - t0 < 8000:
		await get_tree().physics_frame
	check(not d.vitals.dead, "A new life starts after the countdown")
	check(d.is_egg() and d.age_days == 0.0, "as a new egg (%s, day %.2f)" % [d.stage.id, d.age_days])
	check(_flat(d.global_position, nest) < 0.5, "in the nest (%.1f m)" % _flat(d.global_position, nest))
	for s in Vitals.STATS:
		check(d.vitals.stat(s).is_full(), "%s is full" % s)
	var body: FoodItem = null
	for it: FoodItem in world().items.items.values():
		if it.dragon_type == d.species.id:
			body = it
	check(body != null and _flat(body.position, dead_at) < 1.0, "The hatchling's body lies where it died")
	if body != null:
		note("body_scale", body.scale)
		check(body.scale < 0.5, "at a hatchling's size (%.2f)" % body.scale)
	check(player.deaths == 1, "One death counted (%d)" % player.deaths)
	check(await wait_for_landing(30.0), "The new egg rests in the nest")
	if not is_headless():
		await wait_seconds(0.5)
		await _shot("nest_new_egg")

	# A dead egg leaves nothing and is a new egg again.
	var items := world().items.items.size()
	DebugConsole.execute("kill")
	t0 = game_msec()
	while (d.vitals.dead or t0 == game_msec()) and game_msec() - t0 < 8000:
		await get_tree().physics_frame
	check(d.is_egg() and not d.vitals.dead, "A dead egg starts again as an egg")
	check(world().items.items.size() == items, "and leaves no body")
	check(_flat(d.global_position, nest) < 0.5, "in the nest")
	note("age", DebugConsole.execute("age"))
	var said := DebugConsole.execute("nest")
	note("nest_command", said)
	check(said.begins_with("%s nest at" % d.species.id), "nest says where the nest is")
	check(DebugConsole.execute("nest earth").begins_with("earth nest at"), "and another species' nest")


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _shot(label: String) -> void:
	if is_headless():
		return
	var d := dragon()
	main().dragon_camera.yaw = d.motion.yaw + PI * 0.7
	main().dragon_camera.pitch = -0.45
	await wait_seconds(0.8)

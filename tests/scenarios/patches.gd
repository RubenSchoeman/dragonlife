extends AbilityScenario
## Phase 31 part b, task 1: ground patches. The console lays frost in front
## of the dragon: standing in it slows the dragon (its own machine reads
## its copy) and a deer (the server); no fire catches in it and laying it
## puts a fire out. Ice laid on deep water is a floor: the dragon stands and
## walks on it instead of swimming and falls in when it goes. A breath and a
## shot whose ability names a patch lay it where they meet land or water.
## With a renderer: pictures of frost on the land and ice on the sea.
const TAGS := ["visual"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 200.0


func run() -> void:
	var d := dragon()
	var s := session()
	var patches := s.patches
	var field := patches.field
	var frost := PatchDef.load_by_id(&"frost")
	var ice := PatchDef.load_by_id(&"ice")
	check(frost != null and ice != null, "The frost and ice patches are content")
	check(world().patches == field, "The world holds the patches")
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	s.fauna.paused = true
	check(DebugConsole.execute("patch list").contains("ice"), "The console lists the kinds")

	# Frost in front of the dragon slows it and a deer.
	var out := DebugConsole.execute("patch frost 6")
	note("lay_frost", out)
	check(out.begins_with("Patch"), "The console lays frost (%s)" % out)
	check(field.patches.size() == 1, "One patch lies")
	var spot: PatchSpot = field.patches.values()[0] if not field.patches.is_empty() else null
	if spot == null:
		return
	if not is_headless():
		look_from_side()
		await wait_seconds(0.8)
		check(patches.view.counts.get(&"disc", 0) == 1, "The frost is drawn")
		await screenshot("frost")
	check(is_equal_approx(d.motion.speed_factor, 1.0), "Out of the frost the dragon is not slowed")
	s.teleport_local(spot.position + Vector3.UP * 0.5)
	await wait_seconds(1.0)
	note("speed_factor_in_frost", d.motion.speed_factor)
	check(absf(d.motion.speed_factor - frost.slow) < 0.01, "In the frost the dragon is slowed to x%.2f (got %.2f)" % [frost.slow, d.motion.speed_factor])
	check(DebugConsole.execute("patch").contains("here: frost"), "The console reports the frost under the dragon")
	var deer := s.fauna.spawn(fauna_def(&"deer"), 1.0, spot.position + Vector3(1.0, 0.0, 0.0))
	await wait_seconds(0.6)
	check(deer.effects.is_slowed() and absf(deer.effects.speed_factor() - frost.slow) < 0.01, "A deer in the frost is slowed (%s)" % deer.effects.describe())
	s.fauna.remove(deer.id)
	s.teleport_local(spot.position + Vector3(12.0, 0.5, 0.0))
	await wait_seconds(1.0)
	check(is_equal_approx(d.motion.speed_factor, 1.0), "Out of it again: full speed")

	# No fire catches in frost, and laying frost puts a fire out.
	check(s.fires.light_at(spot.position, false) == null, "No fire catches in the frost")
	var fire_at := spot.position + Vector3(0.0, 0.0, 15.0)
	fire_at.y = world().shape.height_at(fire_at.x, fire_at.z)
	var fire := s.fires.light_at(fire_at, false)
	check(fire != null, "Fire catches beside it")
	if fire != null:
		patches.lay(frost, fire_at)
		check(not s.fires.field.fires.has(fire.id), "Laying frost on it puts it out")

	# A breath that names a patch lays it where it meets the ground.
	field.clear()
	var breath := (AbilityDef.load_by_id(&"frost_breath") as AbilityDef).duplicate() as AbilityDef
	breath.patch = &"frost"
	breath.water_patch = &"ice"
	var own := d.ability
	d.ability = breath
	d.vitals.energy.add(100.0)
	aim_at(ahead(7.0))
	await breathe(1.0)
	var laid := field.patches.values()
	check(not laid.is_empty(), "A breath lays its patch on the ground (%s)" % field.describe())
	check(not laid.is_empty() and (laid[0] as PatchSpot).by == d.net_id and not (laid[0] as PatchSpot).on_water,
			"frost on land, laid by the dragon")
	check(field.patches.size() <= 4, "A held breath feeds its patch rather than piling up (%d)" % field.patches.size())

	# A shot that names a patch lays it where it lands.
	field.clear()
	var shot := (AbilityDef.load_by_id(&"rock_spit") as AbilityDef).duplicate() as AbilityDef
	shot.patch = &"frost"
	d.ability = shot
	d.vitals.energy.add(100.0)
	aim_at(ahead(12.0))
	check(s.abilities.shoot(multiplayer.get_unique_id()) == "shot", "The dragon spits")
	await wait_seconds(2.0)
	check(field.patches.size() == 1, "The shot lays frost where it lands (%s)" % field.describe())
	if field.patches.size() == 1:
		var p: PatchSpot = field.patches.values()[0]
		note("shot_patch_from_landing", p.position.distance_to(s.abilities.last_landing))
		check(p.position.distance_to(s.abilities.last_landing) < 1.0, "at the landing")
	d.ability = own

	# Ice on deep water is a floor.
	field.clear()
	var shape := world().shape
	var start := d.global_position
	var deep := TestLevelShape.POOL_CENTRE  # the test level's pool, 10 m deep
	check(shape.water_depth_at(deep.x, deep.y) > 6.0, "Deep water to freeze")
	for i in range(-1, 4):
		for j in range(-1, 2):
			patches.lay(ice, Vector3(deep.x + i * 4.0, TerrainShape.SEA_LEVEL, deep.y + j * 4.0), true)
	check(field.patches.size() == 15, "Ice laid (%d)" % field.patches.size())
	s.teleport_local(Vector3(deep.x, 6.0, deep.y))
	await wait_seconds(3.0)
	note("on_ice", "%s mode %s y %.2f colliders %d" % [str(d.global_position.snapped(Vector3.ONE * 0.1)),
			DragonMode.NAMES[d.motion.mode], d.global_position.y, patches.ice.count()])
	check(patches.ice.count() > 0, "Colliders lie under the ice")
	check(d.motion.mode == DragonMode.GROUND, "The dragon stands on the ice (mode %s)" % DragonMode.NAMES[d.motion.mode])
	check(absf(d.global_position.y - TerrainShape.SEA_LEVEL) < 0.3, "on the water's surface (y %.2f)" % d.global_position.y)
	check(d.submersion() < 0.0, "and is not in the water")
	d.input.look_yaw = PI * 0.5  # face +x, along the ice
	d.motion.yaw = d.input.look_yaw
	d.input.move = Vector2(0.0, 1.0)
	var from := d.global_position
	await wait_seconds(1.0)
	d.input.clear()
	note("walked_on_ice", d.global_position.distance_to(from))
	check(d.global_position.distance_to(from) > 2.0 and d.motion.mode == DragonMode.GROUND,
			"It walks on the ice (%.1f m, %s)" % [d.global_position.distance_to(from), DragonMode.NAMES[d.motion.mode]])
	if not is_headless():
		look_from_side()
		await wait_seconds(0.8)
		check(patches.view.counts.get(&"ice", 0) == 15, "The ice is drawn")
		await screenshot("ice")

	# The ice goes: the dragon falls in and swims.
	check(DebugConsole.execute("patch clear").contains("15"), "The console takes the ice away")
	await wait_seconds(2.5)
	check(patches.ice.count() == 0, "and its colliders go")
	check(d.motion.mode == DragonMode.SWIM, "The dragon swims again (mode %s)" % DragonMode.NAMES[d.motion.mode])

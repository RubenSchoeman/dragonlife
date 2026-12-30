extends AbilityScenario
## Owner request 2026-11-27: wildfire. A fire dragon breathes at a forest
## tree: the ground where the breath hits burns, the tree catches, and the
## fire spreads to neighbouring trees up to the blaze limit (set low here
## with the console); burnt trees are gone (not climbable) until they grow
## back. A deer standing in burning ground is hurt and set burning; a fire
## dragon standing in it takes a fifth of the damage. Water puts it out.
## Owner request 2026-12-27: burning ground creeps through the forest's
## grass and leaves charred ground, which (with the burnt trees) comes back
## after a few in-game days; rain puts fires out.
## With a renderer: pictures of the burning forest (by day and lit up at
## night) and of charred trunks. On the test level: its grove of pines and
## bushes 1 km south (TestLevelShape.PLANTS), in its short grass.
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := ["visual"]


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var d := dragon()
	var s := session()
	var fires := s.fires
	var field := fires.field
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	check(d.ability.id == &"fire_breath", "A fire dragon breathes fire")
	s.fauna.paused = true
	DebugConsole.execute("weather clear now")
	DebugConsole.execute("storm stop")
	# A storm may drift over and rain on the test fires (it only dies away
	# slowly): no rain on the fires until the rain check below.
	var real_rain := field.rain_at
	field.rain_at = func(_p: Vector3) -> float: return 0.0

	# A forest tree with flammable neighbours.
	var tree := _forest_tree()
	check(not tree.is_empty(), "There is a tree with neighbours in the forest")
	if tree.is_empty():
		return
	var base: Vector3 = tree["position"]
	note("tree", "%s at %s" % [(tree["def"] as FloraDef).id, str(base.snapped(Vector3.ONE))])
	check(await stand_facing(base, 9.0), "The dragon stands by the tree")
	await wait_seconds(0.5)
	check(DebugConsole.execute("fire max 6").contains("6"), "The console sets the blaze limit")

	# Breathing at the tree lights it.
	aim_at(base + Vector3.UP * 3.0)
	var tries := 0
	while not field.is_burning(tree["key"]) and tries < 6:
		await breathe(1.0)
		tries += 1
	note("breath_seconds_to_light", tries)
	check(field.is_burning(tree["key"]), "The tree catches fire (%s)" % field.describe())
	# Breathing at the ground lights it where the breath lands. (Aimed up
	# the trunk the breath goes there since abilities land at the crosshair,
	# and on a slope the ground may be out of the cone.)
	var mid := d.global_position.lerp(base, 0.5)
	aim_at(Vector3(mid.x, world().shape.height_at(mid.x, mid.z), mid.z))
	tries = 0
	while int(field.stats.get("ground", 0)) == 0 and tries < 4:
		await breathe(0.5)
		tries += 1
	check(int(field.stats.get("ground", 0)) > 0, "The ground where the breath hit burns (%s)" % field.describe())
	aim_at(base + Vector3.UP * 3.0)
	var blaze_id := (field.fires.values().filter(func(f: FireSpot) -> bool: return f.plant_key == tree["key"])[0] as FireSpot).blaze

	# The fire spreads (faster here) but no further than the blaze limit.
	DebugConsole.execute("fire spread 6")
	await wait_seconds(14.0)
	var lit := int((field.blazes.get(blaze_id, {"lit": 0}) as Dictionary)["lit"])
	note("blaze_lit", lit)
	note("fire", field.describe())
	check(int(field.stats.get("spread", 0)) > 0, "Fire spreads to other plants")
	check(int(field.stats.get("grass", 0)) > 0, "Fire creeps through the forest's grass (%s)" % str(field.stats))
	check(not field.scars.is_empty(), "and chars the ground (%d scars)" % field.scars.size())
	check(lit <= 6, "No more plants than the blaze limit (%d)" % lit)
	if not is_headless():
		await wait_seconds(1.0)
		check(fires.view.flame_count() > 0, "Flames are drawn (%d)" % fires.view.flame_count())
		await screenshot("forest_fire")
		# At night the fire lights up the forest round it.
		fires.view.darkness_override = 0.0
		await wait_seconds(0.5)
		check(fires.view.light_count() == 0, "No fire light by day")
		world().clock.set_hour(23.0)
		fires.view.darkness_override = -1.0
		await wait_seconds(1.5)
		check(fires.view.light_count() > 0, "At night the fire lights its surroundings (%d lights)" % fires.view.light_count())
		check(fires.view.light_count() <= FireLightRules.MAX_LIGHTS, "but with few lights")
		await screenshot("forest_fire_night")
		world().clock.set_hour(9.0)

	# A deer in burning ground is hurt and set burning.
	d.input.ability = false
	var spot := fires.light_at(ahead(5.0) + Vector3(4.0, 0.0, 0.0), false)
	check(spot != null, "The console lights burning ground")
	if spot != null:
		var deer := s.fauna.spawn(fauna_def(&"deer"), 1.0, spot.position)
		var before := deer.health
		await wait_seconds(2.5)
		note("deer_lost", before - deer.health)
		check(before - deer.health > 10.0, "The deer in the fire is hurt (%.1f)" % (before - deer.health))
		check(deer.effects.is_burning(), "and set burning")
		s.fauna.remove(deer.id)
		# The fire dragon in its own fire: a fifth of the damage.
		var h0 := d.vitals.health.value
		s.teleport_local(spot.position + Vector3.UP * 0.5)
		await wait_seconds(2.0)
		var lost := h0 - d.vitals.health.value
		note("dragon_lost_2s", lost)
		note("dragon_in_fire", "%s fire at %s, hits %d, h0 %.1f" % [str(d.global_position.snapped(Vector3.ONE * 0.1)),
				str(spot.position.snapped(Vector3.ONE * 0.1)), int(field.stats.get("dragon_hits", 0)), h0])
		check(lost > 0.5 and lost < FireRules.contact_damage(2.0) * 0.5, "A fire dragon shrugs off most of it (%.1f)" % lost)

	# Burnt trees are gone until they grow back.
	DebugConsole.execute("fire spread 0")
	for f: FireSpot in field.fires.values():
		f.ends = minf(f.ends, s.server_seconds() + 1.0)
	await wait_seconds(2.0)
	check(field.burnt.has(tree["key"]), "The tree burnt down")
	check(field.fires.is_empty(), "Every fire went out")
	var trunk := s.combat.trees.nearest_trunk(base + Vector3.UP * 2.0, 0.5)
	check(trunk.is_empty() or trunk["key"] != tree["key"], "A burnt tree cannot be climbed")
	if not is_headless():
		await wait_seconds(1.0)
		check(fires.view.char_count() > 0, "Charred trunks are drawn (%d)" % fires.view.char_count())
		check(world().flora_layer.burnt_count() >= 1, "The burnt tree is listed as burnt")
		check(not world().flora_layer.is_drawn(base), "The burnt tree is no longer drawn (only its charred trunk)")
		var sc: Array = field.scars.values()[0]
		var painted := fires.view.scorch.sample(float(sc[0]), float(sc[1]))
		check(painted.x > 0.5, "The charred ground is painted for the terrain and grass (%s)" % str(painted))
		await screenshot("burnt_forest")
		var cam := camera()
		cam.global_position = Vector3(float(sc[0]), world().shape.height_at(float(sc[0]), float(sc[1])) + 14.0, float(sc[1]) + 10.0)
		cam.look_at(Vector3(float(sc[0]), world().shape.height_at(float(sc[0]), float(sc[1])), float(sc[1])))
		await wait_seconds(1.0)
		await screenshot("charred_ground")
		main().set_freecam(false)

	# Bushes and reeds burn down too (owner play-test 2026-12-27).
	var small := _small_plant(d.global_position)
	check(not small.is_empty(), "There is a bush or reed near by")
	if not small.is_empty():
		note("small_plant", "%s at %s" % [(small["def"] as FloraDef).id, str((small["position"] as Vector3).snapped(Vector3.ONE * 0.1))])
		if not is_headless():
			var waited_show := 0.0
			while not world().flora_layer.is_drawn(small["position"]) and waited_show < 5.0:
				await wait_seconds(0.25)
				waited_show += 0.25
			check(world().flora_layer.is_drawn(small["position"]), "The bush is drawn before it burns")
		var sb := field.new_blaze()
		var sf := field.light_plant(small, s.server_seconds(), sb)
		check(sf != null, "The bush catches")
		if sf != null:
			sf.ends = minf(sf.ends, s.server_seconds() + 1.0)
		await wait_seconds(2.0)
		check(field.burnt.has(small["key"]), "The bush burnt down (%s)" % field.describe())
		if not is_headless():
			await wait_seconds(0.5)
			check(not world().flora_layer.is_drawn(small["position"]), "The burnt bush is no longer drawn, at once")

	# Water puts fire out: a water jet, and the console.
	var wet := fires.light_at(ahead(6.0), false)
	check(wet != null, "Burning ground to put out")
	if wet != null:
		var fire_ab := d.ability
		d.ability = AbilityDef.load_by_id(&"water_jet")
		d.vitals.energy.add(100.0)
		aim_at(wet.position + Vector3.UP * 0.5)
		await breathe(0.6)
		d.ability = fire_ab
		check(not field.fires.has(wet.id), "A water jet puts the fire out (%s)" % str(field.stats))
	# The jet left wet ground there (Phase 31): no fire until it dries.
	check(fires.light_at(ahead(6.0), false) == null, "The wet ground will not catch")
	s.patches.field.clear()
	check(fires.light_at(ahead(6.0), false) != null, "Dry again, it can be lit")
	check(DebugConsole.execute("fire douse 20").begins_with("Put out 1"), "The console puts it out")

	# Rain puts fires out.
	var rained := fires.light_at(ahead(12.0), false)
	check(rained != null, "Burning ground for the rain")
	field.rain_at = real_rain
	DebugConsole.execute("weather rain now")
	var waited := 0.0
	while rained != null and field.fires.has(rained.id) and waited < 30.0:
		await wait_seconds(0.5)
		waited += 0.5
	note("rain_out_seconds", waited)
	check(rained == null or not field.fires.has(rained.id), "Rain puts the fire out (%s)" % str(field.stats))
	DebugConsole.execute("weather clear now")
	for f: FireSpot in field.fires.values():
		field.put_out(f)

	# A few in-game days later the charred ground and the burnt trees are back.
	var burnt_before := field.burnt.size()
	check(burnt_before > 0 and not field.scars.is_empty(), "Burnt trees and charred ground before the days pass")
	world().clock.seconds += field.scar_life() * 0.5
	await wait_seconds(0.5)
	check(field.burnt.size() == burnt_before, "Still burnt after %.1f in-game days" % (FireRules.SCAR_DAYS * 0.5))
	world().clock.seconds += field.scar_life() * 0.55
	await wait_seconds(0.5)
	check(field.burnt.is_empty(), "Burnt trees grew back after %d in-game days (%d left)" % [FireRules.BURNT_DAYS, field.burnt.size()])
	check(field.scars.is_empty(), "The charred ground is gone (%d scars left)" % field.scars.size())
	if not is_headless():
		var waited_back := 0.0
		while not world().flora_layer.is_drawn(base) and waited_back < 8.0:
			await wait_seconds(0.25)
			waited_back += 0.25
		check(world().flora_layer.is_drawn(base), "The tree is drawn again once it grew back")
	DebugConsole.execute("fire clear")
	check(field.burnt.is_empty() and field.fires.is_empty(), "fire clear: all out, burnt trees back")
	DebugConsole.execute("fire spread 1")
	DebugConsole.execute("fire max %d" % FireRules.MAX_BLAZE)
	s.fauna.paused = false


## The nearest flammable plant that is not a tree within 60 m of `at`, or {}.
func _small_plant(at: Vector3) -> Dictionary:
	var best := {}
	var best_d := INF
	for p in session().fires.plants_near(at, 60.0):
		var def: FloraDef = p["def"]
		if def.climbable or session().fires.field.is_burning(p["key"]):
			continue
		var dd := (p["position"] as Vector3).distance_to(at)
		if dd < best_d:
			best_d = dd
			best = p
	return best


## The grove's first pine (TestLevelShape.PLANTS): a tree with at least
## three flammable plants within its spread reach, or {}.
func _forest_tree() -> Dictionary:
	var w := world()
	var d := dragon()
	if w.shape is TestLevelShape:
		return placed_plant(&"pine")
	var area := w.biomes.find(w.shape, &"forest", Vector2(d.global_position.x, d.global_position.z))
	if area == Vector2.INF:
		return {}
	for ring in 30:
		for p in TerrainShape._ring_points(ring):
			var at := area + Vector2(p) * 16.0
			var centre := Vector3(at.x, w.shape.height_at(at.x, at.y), at.y)
			for plant in session().fires.plants_near(centre, 10.0):
				var def: FloraDef = plant["def"]
				if not def.climbable or w.shape.water_depth_at(at.x, at.y) > 0.0:
					continue
				var near := session().fires.plants_near(plant["position"], FireRules.spread_reach(float(plant["scale"])))
				if near.size() >= 4:
					return plant
	return {}


extends AbilityScenario
## Phase 31 part b, task 2: the base abilities change the world. A water
## jet wets the ground where it lands (no fire catches there) and waters a
## farm plot that needs it; frost breath frosts the land (and puts a fire
## out) and freezes the sea into ice; rock spit knocks down the tree it
## lands on (gone for climbing, drawn lying, grows back). With a renderer:
## pictures of each. See docs/design/kin.md, "Part b".
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := ["visual"]


func timeout_seconds() -> float:
	return 240.0


func wants_farms() -> bool:
	return true


func run() -> void:
	var d := dragon()
	var s := session()
	var field := s.patches.field
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	s.fauna.paused = true  # animals and farmers stand still

	await _water_jet_wets(d, s, field)
	await _water_jet_waters_a_plot(d, s)
	await _frost_on_land(d, s, field)
	await _frost_on_the_sea(d, s, field)
	await _rock_knocks_a_tree(d, s)


## The jet aimed at the ground lays wet ground there; no fire catches in it.
func _water_jet_wets(d: Dragon, s: Session, field: PatchField) -> void:
	field.clear()
	check(DebugConsole.execute("ability water_jet").contains("water_jet"), "Switch to the water jet")
	d.vitals.energy.add(100.0)
	aim_at(ahead(7.0))
	await breathe(1.0)
	var wet := _spots(field, &"wet")
	note("wet_patches", wet.size())
	check(not wet.is_empty(), "The jet wets the ground it lands on (%s)" % field.describe())
	if wet.is_empty():
		return
	var spot: PatchSpot = wet[0]
	check(spot.by == d.net_id and not spot.on_water, "on land, laid by the dragon")
	check(s.fires.light_at(spot.position, false) == null, "No fire catches on wet ground")
	if not is_headless():
		await look_from_side()
		await wait_seconds(0.8)
		await screenshot("wet")


## A sown plot waiting for water is watered by the jet.
func _water_jet_waters_a_plot(d: Dragon, s: Session) -> void:
	var site := world().farm_sites().nearest(d.global_position, FarmCommands.LOOK)
	check(site != null, "A farm near the start")
	if site == null:
		return
	var fw := s.fauna.farm_work
	var work := fw.work_of(site)
	check(not site.plots.is_empty(), "with plots")
	if site.plots.is_empty():
		return
	var plot: FarmPlot = site.plots[0]
	work.set_plot(plot.index, FieldRules.SOWN, &"wheat", ProduceRules.hours_of(world().clock))
	var state: PlotState = work.plots[plot.index]
	check(FieldRules.job_of(state) == FieldRules.WATER, "The sown wheat waits for water")
	check(await stand_facing(plot.centre, 9.0), "The dragon stands by the plot")
	var before := int(s.abilities.stats.get("plots_watered", 0))
	d.vitals.energy.add(100.0)
	aim_at(plot.centre)
	await breathe(0.6)
	note("plot_watered", state.watered)
	check(state.watered, "The jet waters it (%s)" % FieldRules.STAGE_NAMES[state.stage])
	check(FieldRules.job_of(state) != FieldRules.WATER, "no farmer's water job left")
	check(int(s.abilities.stats.get("plots_watered", 0)) == before + 1, "counted once (%s)" % [s.abilities.stats])


## Frost breath frosts the land and puts out a fire it lands on.
func _frost_on_land(d: Dragon, s: Session, field: PatchField) -> void:
	field.clear()
	check(DebugConsole.execute("ability frost_breath").contains("frost_breath"), "Switch to frost breath")
	var at := ahead(6.0)
	var fire := s.fires.light_at(at, false)
	check(fire != null, "A fire burns ahead")
	d.vitals.energy.add(100.0)
	aim_at(at)
	await breathe(1.0)
	var frost := _spots(field, &"frost")
	note("frost_patches", frost.size())
	check(not frost.is_empty() and not (frost[0] as PatchSpot).on_water, "The breath frosts the land (%s)" % field.describe())
	check(fire == null or not s.fires.field.fires.has(fire.id), "and puts the fire out")
	check(_spots(field, &"ice").is_empty(), "no ice on land")
	if not is_headless():
		await look_from_side()
		await wait_seconds(0.8)
		await screenshot("frost")


## Standing on the shore, frost breath at the sea lays ice on it.
func _frost_on_the_sea(d: Dragon, s: Session, field: PatchField) -> void:
	field.clear()
	var shape := world().shape
	var start := Vector2(d.global_position.x, d.global_position.z)
	var water := shape.find_water(start, 4.0)
	var inland := shape.find_land(water)
	var to_sea := (water - inland).normalized()
	# Walk from the land to the sea: the first point under water is the shore.
	var shore := inland
	for i in 400:
		var p := inland + to_sea * float(i)
		if shape.water_depth_at(p.x, p.y) > 0.3:
			shore = p
			break
	var stand := shore - to_sea * 6.0
	check(shape.height_at(stand.x, stand.y) > TerrainShape.SEA_LEVEL + 0.3, "A shore to stand on")
	s.teleport_local(Vector3(stand.x, shape.height_at(stand.x, stand.y) + 1.0, stand.y))
	check(await wait_for_landing(30.0), "The dragon stands on the shore")
	var yaw := atan2(-to_sea.x, -to_sea.y)
	d.motion.yaw = yaw
	d.rotation.y = yaw
	var target := shore + to_sea * 4.0
	d.vitals.energy.add(100.0)
	aim_at(Vector3(target.x, TerrainShape.SEA_LEVEL, target.y))
	await breathe(1.0)
	var ice := _spots(field, &"ice")
	note("ice_patches", ice.size())
	check(not ice.is_empty() and (ice[0] as PatchSpot).on_water, "The breath freezes the sea into ice (%s)" % field.describe())
	if not is_headless():
		await look_from_side()
		await wait_seconds(0.8)
		await screenshot("ice")


## A rock spat at a tree knocks it down: gone for climbing, lying, grows back.
func _rock_knocks_a_tree(d: Dragon, s: Session) -> void:
	var tree := _find_tree()
	check(not tree.is_empty(), "A tree in the forest")
	if tree.is_empty():
		return
	var foot: Vector3 = tree["position"]
	check(await stand_facing(foot, 10.0), "The dragon stands by the tree")
	check(DebugConsole.execute("ability rock_spit").contains("rock_spit"), "Switch to rock spit")
	var trees := s.combat.trees
	var trunk := trees.nearest_trunk(foot + Vector3.UP, 1.5)
	check(not trunk.is_empty() and trunk["key"] == tree["key"], "Its trunk can be climbed")
	if not is_headless():
		await _look_at_foot(foot)
		await screenshot("before_knock")
		d = dragon()
	d.vitals.energy.add(100.0)
	aim_at(foot + Vector3.UP * 1.5)
	check(s.abilities.shoot(multiplayer.get_unique_id()) == "shot", "The dragon spits a rock at it")
	await wait_seconds(2.0)
	var gone: Array = s.fires.field.burnt.get(tree["key"], [])
	note("knocked", "%s; stats %s; foot %s; dragon %s; landing %s" % [str(gone), s.abilities.stats, foot, d.global_position, s.abilities.last_landing])
	check(not gone.is_empty() and bool(gone[4]), "The tree is knocked down (landing %s)" % str(s.abilities.last_landing))
	check(int(s.abilities.stats.get("plants_knocked", 0)) >= 1, "counted")
	trunk = trees.nearest_trunk(foot + Vector3.UP, 1.5)
	check(trunk.is_empty() or trunk["key"] != tree["key"], "Its trunk is gone for climbing")
	if not is_headless():
		await wait_seconds(0.5)
		check(s.fires.view.char_count() >= 1, "It is drawn lying")
		check(world().flora_layer.burnt_count() >= 1, "and its standing self is hidden")
		await _look_at_foot(foot)
		await screenshot("knocked")
	if not gone.is_empty():
		s.fires.field.step(float(gone[3]) + 1.0, 0.25)
		check(not s.fires.field.burnt.has(tree["key"]), "It grows back in time")


## The free camera looks down on a tree's foot from the side away from the dragon.
func _look_at_foot(foot: Vector3) -> void:
	var cam := camera()
	cam.global_position = foot + Vector3(9.0, 8.0, -9.0)
	cam.aim_at(foot)
	await wait_seconds(1.5)


## Patches of kind `id` lying now.
func _spots(field: PatchField, id: StringName) -> Array:
	return field.patches.values().filter(func(p: PatchSpot) -> bool: return p.def.id == id)


## A climbable tree in the nearest forest (on the test level: the nearest
## placed one, the oak by the spawn), or {}.
func _find_tree() -> Dictionary:
	var w := world()
	var d := dragon()
	if w.shape is TestLevelShape:
		var best := {}
		for p: Dictionary in TestLevelShape.PLANTS:
			for at in TestLevelShape.plants_of(p["id"]):
				for plant in session().fires.plants_near(at, 1.0):
					if (plant["def"] as FloraDef).climbable and (best.is_empty() \
							or d.global_position.distance_to(plant["position"]) < d.global_position.distance_to(best["position"])):
						best = plant
		return best
	var area := w.biomes.find(w.shape, &"forest", Vector2(d.global_position.x, d.global_position.z))
	if area == Vector2.INF:
		return {}
	for ring in 30:
		for p in TerrainShape._ring_points(ring):
			var at := area + Vector2(p) * 16.0
			var ground := Vector3(at.x, w.shape.height_at(at.x, at.y), at.y)
			for plant in session().fires.plants_near(ground, 10.0):
				if (plant["def"] as FloraDef).climbable and w.shape.height_at(at.x, at.y) > TerrainShape.SEA_LEVEL + 2.0:
					return plant
	return {}

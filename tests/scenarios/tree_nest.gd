extends AbilityScenario
## Phase 30 task 4: a nest in an ancient tree's crown. An earth dragon,
## which on the ground needs a deep, enclosed hollow, finds the open crown
## floor good enough (the crown shelters every kind); it builds there, gets a
## mate and lays an egg, and the egg and the mate (NPC dragons, no physics)
## stay up on the crown floor. See docs/design/ancient_trees.md, decisions 8
## and 9.
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []

const DRAGON_TYPE := &"earth"


func timeout_seconds() -> float:
	return 300.0


func run() -> void:
	var d := dragon()
	var s := session()
	var nesting := s.nesting
	var brood := s.brood
	var w := world()
	check(await wait_for_landing(60.0), "The dragon lands")

	# A tree whose crown suits an earth dragon (its land, water near).
	var def := NestDef.of(DRAGON_TYPE)
	var site: AncientTreeSite = null
	for t in w.ancient_trees().near(d.global_position, WorldCommands.TREE_LOOK):
		var spot := t.crown_point() + Vector3(2.0, 0.5, 1.0)
		if NestRules.is_buildable(NestRules.report(def, d.def, nesting.survey(def, spot))):
			site = t
			break
	check(site != null, "An ancient tree an earth dragon may nest in")
	if site == null:
		return
	note("site", "%s %s crown %s" % [site.id, site.def.id, site.crown_point()])
	DebugConsole.execute("tptree %s crown" % site.id)
	await _until(func() -> bool: return w.tree_layer.is_in(site.id), 90.0)
	check(await wait_for_landing(30.0), "It lands on the crown floor")
	var crown := site.crown_point()
	check(absf(d.global_position.y - crown.y) < 3.0, "up in the crown (%.1f, floor %.1f)" % [d.global_position.y, crown.y])

	var report := DebugConsole.execute("nest check")
	note("report", report)
	check(report.contains(NestRules.IN_TREE) and report.contains("Good enough"), "The crown counts as shelter and the spot is good enough")
	check(not report.contains("not deep enough") and not report.contains("too open"), "No complaint of depth or openness")

	await _hold_nest_key()
	var nest := nesting.nest_of(d.player_name)
	check(nest != null, "A nest is built in the crown (%s)" % "\n".join(nesting.current_message()))
	if nest == null:
		return
	note("nest", nest.describe())
	check(absf(nest.position.y - crown.y) < 1.5, "on the crown floor (%.1f, floor %.1f)" % [nest.position.y, crown.y])
	for m: String in ["dry_grass 9", "horn 2", "stick 2"]:
		DebugConsole.execute("nest give " + m)

	# A mate, up here.
	var adult := GrowthRules.adult(GrowthRules.stages())
	var wild := s.wild.spawn_at(DragonDef.load_by_id(DRAGON_TYPE), adult, nest.position + Vector3(0.0, 1.0, 8.0))
	wild.brain.hunger = 0.0
	wild.brain.thirst = 0.0
	wild.brain.hours_to_patrol = 1000.0
	note("wild_y", wild.dragon.global_position.y)
	check(absf(wild.dragon.global_position.y - crown.y) < 3.0, "A wild dragon put on the crown stands on it (%.1f)" % wild.dragon.global_position.y)
	await _until(func() -> bool: return wild.brain.state == WildBrain.State.WARN, 3.0)
	DebugConsole.execute("court accept")
	DebugConsole.execute("mate settle")
	var g := s.mates.mate_of(d.player_name)
	check(g != null and nest.has_mate(), "The player has a mate at the tree nest")
	if g == null:
		return

	# An egg.
	DebugConsole.execute("food 100")
	await _hold_nest_key()
	var eggs := brood.of_nest(nest.id)
	check(eggs.size() == 1, "Holding the nest key lays an egg (%s)" % brood.last_refusal)
	if eggs.is_empty():
		return
	var egg := eggs[0].dragon

	# Time passes: everything stays up.
	await wait_seconds(6.0)
	note("egg_y", egg.global_position.y)
	note("mate_y", g.dragon.global_position.y)
	check(absf(egg.global_position.y - nest.position.y) < 1.5, "The egg lies in the tree nest (%.1f, nest %.1f)" % [egg.global_position.y, nest.position.y])
	check(g.dragon.global_position.y > crown.y - 3.0, "The mate is still up in the tree (%.1f)" % g.dragon.global_position.y)

	if not is_headless():
		var cam := camera()
		cam.global_position = nest.position + Vector3(-18.0, 10.0, -14.0)
		cam.aim_at(nest.position)
		await wait_seconds(2.0)


func _hold_nest_key() -> void:
	var d := dragon()
	d.input.nest = true
	await wait_seconds(NestService.HOLD_SECONDS + 0.4)
	d.input.nest = false
	await wait_physics_frames(3)


func _until(done: Callable, seconds: float) -> bool:
	var deadline := game_msec() + int(seconds * 1000.0)
	while game_msec() < deadline:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()

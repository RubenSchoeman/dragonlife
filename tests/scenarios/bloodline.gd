extends AbilityScenario
## Phase 10 task 6: bloodline (Phase 11 task 4: the heir's XP). A fire adult builds a full nest, wins a mate
## and has a hatchling and an egg (console `young lay`, `young age`). It
## dies away from the nest: after the countdown the player lives on as the
## hatchling (the oldest): its place, age, health and hunger, generation 2;
## a share of its XP and none of its upgrades; the hatchling NPC is gone, the egg stays, the mate stays, sits on the
## egg and counts the player as a young one to feed, and the species'
## mother does not come for it. It dies again and the game is saved while
## it is dead; a second process (`--phase=2`) loads the save: the player
## lives on as the egg (generation 3). Killed there with no young left, its
## line ends: it starts again at the start stage, generation 1, its nest is
## given up and the mate leaves. Phase 2 quits (saving) and phase 1 reads
## the saved generation back.
const TAGS := []

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true

const DRAGON_TYPE := &"fire"
const SAVE := "scenario_bloodline"


func timeout_seconds() -> float:
	return 300.0


func wants_mother() -> bool:
	return true


func run() -> void:
	if Cmdline.user_args().get("phase", "1") == "2":
		await _phase_two()
	else:
		await _phase_one()


func _phase_one() -> void:
	_delete_save()
	var s := session()
	s.world_save = WorldSave.named(SAVE)
	s.world_save.world_seed = world().world_seed
	var d := dragon()
	var nesting := s.nesting
	var brood := s.brood
	var me := player()
	check(await wait_for_landing(60.0), "The dragon lands")
	check(DebugConsole.execute("nest spot").begins_with("Moved to"), "nest spot finds a place")
	check(await wait_for_landing(60.0), "The dragon stands there")
	await _hold_nest_key()
	var nest := nesting.nest_of(d.player_name)
	check(nest != null, "A nest is built")
	if nest == null:
		return
	for m: String in ["dry_grass 9", "horn 2", "stick 2"]:
		DebugConsole.execute("nest give " + m)
	check(me.generation == 1, "A new player is the first of its line")
	check(DebugConsole.execute("bloodline").contains("line ends"), "Without young, `bloodline` says the line would end")

	# A mate, a hatchling and an egg.
	var w := s.wild.spawn_at(DragonDef.load_by_id(&"fire"), GrowthRules.adult(GrowthRules.stages()), d.global_position + Vector3(0.0, 0.0, 25.0))
	w.brain.hunger = 0.0
	w.brain.thirst = 0.0
	w.brain.hours_to_patrol = 1000.0
	await _until(func() -> bool: return w.brain.state == WildBrain.State.WARN, 3.0)
	DebugConsole.execute("court accept")
	DebugConsole.execute("mate settle")
	var g := s.mates.mate_of(d.player_name)
	check(g != null and nest.has_mate(), "The player has a mate at the nest")
	if g == null:
		return
	DebugConsole.execute("young lay")
	DebugConsole.execute("young lay")
	DebugConsole.execute("young age 0.5 1")
	await wait_physics_frames(2)
	var kids := brood.of_nest(nest.id)
	check(kids.size() == 2 and kids[0].dragon.stage.id == &"hatchling" and kids[1].dragon.is_egg(), "A hatchling and an egg in the nest")
	if kids.size() < 2:
		return
	var heir := kids[0]
	var heir_id := heir.dragon.net_id
	heir.brain.hunger = 0.5
	heir.dragon.vitals.health.set_value(heir.dragon.vitals.health.max_value * 0.6)
	var heir_health := heir.dragon.vitals.health.value
	check(DebugConsole.execute("bloodline").contains("hatchling 1"), "`bloodline` names the hatchling (%s)" % DebugConsole.execute("bloodline"))

	# Levelled, with an upgrade (Phase 11 task 4): the heir keeps a share
	# of the XP but none of the ranks.
	s.set_player_xp(me.peer_id, 1700.0)
	check(DebugConsole.execute("upgrade tough_hide").contains("rank 1"), "The parent buys an upgrade")
	var parent_xp := d.experience.xp

	# Die away from the nest.
	_go(nest.position + Vector3(30.0, 0.0, 0.0))
	await wait_for_landing(20.0)
	var heir_at := heir.dragon.global_position
	DebugConsole.execute("kill")
	check(d.vitals.dead, "The player dies")
	check(await _until(func() -> bool: return not d.vitals.dead, Session.RESPAWN_SECONDS + 3.0), "and comes back after the countdown")
	await wait_physics_frames(2)
	check(d.stage.id == &"hatchling" and absf(d.age_days - 0.5) < 0.05, "as the hatchling, its age (%s, day %.2f)" % [d.stage.id, d.age_days])
	check(Territories.flat(d.global_position, heir_at) < 1.5, "where it stood (%.1f m)" % Territories.flat(d.global_position, heir_at))
	check(d.vitals.health.value >= heir_health - 1.0 and d.vitals.health.value < d.vitals.health.max_value * 0.75,
			"with its health (%.0f, it had %.0f of %.0f)" % [d.vitals.health.value, heir_health, d.vitals.health.max_value])
	check(absf(d.vitals.food.fraction() - 0.5) < 0.05, "and its hunger (food %.2f)" % d.vitals.food.fraction())
	check(not s.dragons.has(heir_id) and brood.of_dragon(heir_id) == null, "The hatchling NPC is gone")
	check(nest.young.size() == 1 and brood.of_nest(nest.id).size() == 1 and brood.of_nest(nest.id)[0].dragon.is_egg(), "The egg stays in the nest")
	check(me.generation == 2, "Generation 2 (%d)" % me.generation)
	var heir_xp := LevelRules.heir_xp(parent_xp)
	check(absf(d.experience.xp - heir_xp) < 0.5 and heir_xp > 0.0, "It keeps %.0f %% of the XP (%.1f of %.1f)" % [LevelRules.def().heir_share * 100.0, d.experience.xp, parent_xp])
	check(d.experience.upgrades.is_empty() and s.upgrade_points(d) == LevelRules.points(heir_xp), "but no upgrades: its points are free again (%s, %d)" % [d.experience.upgrades, s.upgrade_points(d)])
	var plain := GrowthRules.grown_def(d.species, d.stage)
	check(absf(d.def.max_health - plain.max_health) < 0.01, "Its health is a plain hatchling's (%.1f, plain %.1f)" % [d.def.max_health, plain.max_health])
	note("heir_xp", [parent_xp, d.experience.xp])
	var said := "\n".join(nesting.current_message())
	check(said.contains("live on as your young hatchling") and said.contains("generation 2") and said.contains("feeds you"), "The HUD says so (%s)" % said)
	note("continue_lines", said)
	check(nesting.nest_of(d.player_name) == nest and nest.has_mate() and s.mates.mate_of(d.player_name) == g, "The nest and the mate stay its own")
	check(not s.combat.can_hurt(g.dragon, d) and not s.combat.can_hurt(d, g.dragon), "It and the mate cannot hurt each other")
	check(brood.needs_of(nest)["eaters"] == 1, "The mate counts the player as a young one to feed")
	check(await _until(func() -> bool: return g.brain.brood, 3.0), "and sits on the egg (the hatchling does not warm it)")
	await wait_seconds(2.0)
	check(s.mothers.mother_of(&"fire") == null, "The species' mother does not come for it")
	check(not d.is_egg() and not d.stage.can_nest, "It is young: it cannot lay")

	# Dies again; saved while dead.
	DebugConsole.execute("kill")
	await wait_physics_frames(2)
	check(d.vitals.dead, "The player dies again")
	var msg := s.save_world()
	check(msg.begins_with("Saved"), "Saved while dead (%s)" % msg)
	var r := WorldSave.read(s.world_save.dir)
	var saved: WorldSave = r.get("save")
	check(saved != null and int((saved.players[d.player_name] as Dictionary).get("generation", 0)) == 2, "The save holds the generation")
	check(saved != null and absf(float((saved.players[d.player_name] as Dictionary).get("xp", 0.0)) - heir_xp) < 0.5, "and the hatchling's XP")

	# Load it in a second process.
	var out := out_dir.path_join("bloodline_phase2")
	DirAccess.make_dir_recursive_absolute(out)
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--",
			"--scenario=bloodline", "--phase=2", "--save=" + SAVE, "--out=" + out])
	var output := []
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	var result: Variant = JSON.parse_string(FileAccess.get_file_as_string(out.path_join("bloodline.json")))
	check(code == 0 and result is Dictionary and result["passed"], "Phase 2 (loading the save) passes: exit %d, %s" % [code, result["failures"] if result is Dictionary else "no result"])
	if result is Dictionary:
		note("phase2", result["notes"])
	if code != 0:
		print("[bloodline] phase 2 output:\n", "\n".join(output))
	var after: Variant = WorldSave.read(s.world_save.dir).get("save")
	if after is WorldSave:
		var p: Dictionary = (after as WorldSave).players.get(d.player_name, {})
		check(int(p.get("generation", 0)) == 1, "Phase 2 saved the new line (generation %d)" % int(p.get("generation", 0)))
		check(((after as WorldSave).nests.get("nests", []) as Array).is_empty(), "and no nest")
	# Phase 1's own quit must not save over it; nothing here needs it.
	s.world_save = null
	_delete_save()


func _phase_two() -> void:
	var s := session()
	var d := dragon()
	var me := player()
	var nest := s.nesting.nest_of(d.player_name)
	check(nest != null and nest.has_mate(), "The nest and its mate come back")
	if nest == null:
		return
	check(d.is_egg(), "Left dead, the player lives on as its egg (%s)" % d.stage.id)
	check(Territories.flat(d.global_position, nest.position) < 1.5, "in the nest (%.1f m)" % Territories.flat(d.global_position, nest.position))
	check(nest.young.is_empty(), "The egg's record is gone from the nest")
	check(me.generation == 3, "Generation 3 (%d)" % me.generation)
	var want := LevelRules.heir_xp(LevelRules.heir_xp(1700.0))
	check(absf(d.experience.xp - want) < 0.5, "It keeps a share of the saved hatchling's XP (%.1f, want %.1f)" % [d.experience.xp, want])
	var said := "\n".join(s.nesting.current_message())
	check(said.contains("live on as your egg") and said.contains("generation 3"), "The HUD says so (%s)" % said)
	check(DebugConsole.execute("bloodline").contains("line ends"), "No young left (%s)" % DebugConsole.execute("bloodline"))
	await wait_seconds(1.5)
	check(s.mates.mate_of(d.player_name) != null, "The mate is in the game")

	# Killed with no young: the line ends.
	DebugConsole.execute("kill")
	check(d.vitals.dead, "The egg dies")
	check(await _until(func() -> bool: return not d.vitals.dead, Session.RESPAWN_SECONDS + 3.0), "and the player comes back")
	await wait_physics_frames(2)
	check(d.stage.id == s.start_stage().id, "at the start stage (%s)" % d.stage.id)
	check(me.generation == 1, "Generation 1 again (%d)" % me.generation)
	check(d.experience.xp == 0.0 and d.experience.upgrades.is_empty(), "A new line starts with no XP (%.1f)" % d.experience.xp)
	check(s.nesting.nest_of(d.player_name) == null, "The nest is given up")
	said = "\n".join(s.nesting.current_message())
	check(said.contains("no young") and said.contains("3 generations") and said.contains("given up"), "The HUD says so (%s)" % said)
	note("new_line_lines", said)
	check(await _until(func() -> bool: return s.mates.mate_of(d.player_name) == null, 2.0), "The mate leaves with the nest")


## Holds the nest key long enough to build, then lets go.
func _hold_nest_key() -> void:
	var d := dragon()
	d.input.nest = true
	await wait_seconds(NestService.HOLD_SECONDS + 0.4)
	d.input.nest = false
	await wait_physics_frames(3)


## Puts the player's dragon just over the ground at `at`.
func _go(at: Vector3) -> void:
	var h := maxf(world().shape.height_at(at.x, at.z), TerrainShape.SEA_LEVEL)
	session().teleport_local(Vector3(at.x, h + 1.5, at.z))


func _until(done: Callable, seconds: float) -> bool:
	var deadline := game_msec() + int(seconds * 1000.0)
	while game_msec() < deadline:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()


func _delete_save() -> void:
	var dir := WorldSave.named(SAVE).dir
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)

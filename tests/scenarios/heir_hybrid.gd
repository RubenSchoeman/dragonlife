extends AbilityScenario
## Phase 31 task a4: a player lives on as a young of another kind. A fire
## dragon with a water mate has a fire + water (steam) young; killed, the
## player lives on as it: its body species, elements and steam breath. The
## save keeps its body, elements and the type it chose (fire); a second
## process (`--phase=2`) asking for fire loads it back as the steam hybrid.
## Killed there with no young, its line ends: a pure fire egg again (the
## type it chose).
const TAGS := []

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true

const DRAGON_TYPE := &"fire"
const SAVE := "scenario_heir_hybrid"


func timeout_seconds() -> float:
	return 300.0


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
	var me := player()
	check(await wait_for_landing(60.0), "The dragon lands")
	check(DebugConsole.execute("nest spot").begins_with("Moved to"), "nest spot finds a place")
	check(await wait_for_landing(60.0), "The dragon stands there")
	d.input.nest = true
	await wait_seconds(NestService.HOLD_SECONDS + 0.4)
	d.input.nest = false
	await wait_physics_frames(3)
	var nest := s.nesting.nest_of(d.player_name)
	check(nest != null, "A nest is built")
	if nest == null:
		return
	check(me.chosen == &"fire", "The player chose fire (%s)" % me.chosen)
	nest.mate = {"species": "water", "elements": ["water"], "health": -1.0, "seed": 5, "cell": [], "since_day": 0.0, "health_at": 0.0}
	DebugConsole.execute("young lay")
	DebugConsole.execute("young age 3.5")
	await wait_physics_frames(3)
	var rec: Dictionary = nest.young[0] if not nest.young.is_empty() else {}
	check(rec.get("elements", []) == ["fire", "water"], "A fire + water young (%s)" % str(rec))
	var body := StringName(str(rec.get("species", "")))
	note("heir_body", body)

	# Dies: lives on as the hybrid young.
	_go(nest.position + Vector3(20.0, 0.0, 0.0))
	await wait_for_landing(20.0)
	DebugConsole.execute("kill")
	check(d.vitals.dead, "The player dies")
	check(await _until(func() -> bool: return not d.vitals.dead, Session.RESPAWN_SECONDS + 3.0), "and comes back")
	await wait_physics_frames(2)
	check(d.species.id == body, "as its young's body, %s (%s)" % [body, d.species.id])
	check(d.elements == ([&"fire", &"water"] as Array[StringName]) and d.ability != null and d.ability.id == &"steam_breath",
			"a steam hybrid with steam breath (%s, %s)" % [str(d.elements), d.ability.id if d.ability != null else &"none"])
	check(d.stage.id == &"juvenile", "a juvenile (%s)" % d.stage.id)
	check(me.chosen == &"fire", "It still chose fire")

	# Saved alive.
	var msg := s.save_world()
	check(msg.begins_with("Saved"), "Saved (%s)" % msg)
	var saved: WorldSave = WorldSave.read(s.world_save.dir).get("save")
	var p: Dictionary = saved.players.get(d.player_name, {}) if saved != null else {}
	check(str(p.get("dragon", "")) == String(body) and p.get("elements", []) == ["fire", "water"] and str(p.get("chosen", "")) == "fire",
			"The save keeps body, elements and choice (%s, %s, %s)" % [p.get("dragon"), p.get("elements"), p.get("chosen")])

	var out := out_dir.path_join("heir_hybrid_phase2")
	DirAccess.make_dir_recursive_absolute(out)
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--",
			"--scenario=heir_hybrid", "--phase=2", "--save=" + SAVE, "--out=" + out, "--expect=" + String(body)])
	var output := []
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	var result: Variant = JSON.parse_string(FileAccess.get_file_as_string(out.path_join("heir_hybrid.json")))
	check(code == 0 and result is Dictionary and result["passed"], "Phase 2 (loading the save) passes: exit %d, %s" % [code, result["failures"] if result is Dictionary else "no result"])
	if code != 0:
		print("[heir_hybrid] phase 2 output:\n", "\n".join(output))
	s.world_save = null
	_delete_save()


func _phase_two() -> void:
	var s := session()
	var d := dragon()
	var me := player()
	var body := StringName(str(Cmdline.user_args().get("expect", "")))
	check(me.chosen == &"fire", "It joined choosing fire (%s)" % me.chosen)
	check(d.species.id == body and d.is_hybrid() and d.ability != null and d.ability.id == &"steam_breath",
			"It comes back as the steam hybrid with a %s body (%s, %s, %s)" % [body, d.species.id, str(d.elements), d.ability.id if d.ability != null else &"none"])
	check(not d.is_egg(), "where it left off, not a new egg (%s)" % d.stage.id)
	await wait_seconds(1.0)

	# Killed with no young: the line ends, a pure fire egg.
	DebugConsole.execute("kill")
	check(d.vitals.dead, "It dies")
	check(await _until(func() -> bool: return not d.vitals.dead, Session.RESPAWN_SECONDS + 3.0), "and comes back")
	await wait_physics_frames(2)
	check(d.species.id == &"fire" and not d.is_hybrid() and d.ability != null and d.ability.id == &"fire_breath",
			"as the type it chose, pure fire (%s, %s)" % [d.species.id, str(d.elements)])
	s.world_save = null


func _until(done: Callable, seconds: float) -> bool:
	var t0 := game_msec()
	while game_msec() - t0 < int(seconds * 1000.0):
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()


func _go(at: Vector3) -> void:
	var h := maxf(world().shape.height_at(at.x, at.z), TerrainShape.SEA_LEVEL)
	session().teleport_local(Vector3(at.x, h + 1.5, at.z))


func _delete_save() -> void:
	var dir := WorldSave.named(SAVE).dir
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)

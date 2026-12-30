extends Scenario
## Phase 4: dig, save, and load the save in a second game process.
## Phase 1 (this run): dig a pit and a chamber, dig once far away (an edit
## whose area is not loaded), dig away a plant; fly far enough that the dug
## area unloads and come back (the edits must survive); save; then start a
## second process (`--phase=2`) on the same save and read its result.
## Phase 2 checks that seed, time, settings, the player's place and every
## edit came back, then quits (which saves again: checked by phase 1).
const TAGS := ["smoke", "world"]

const SAVE := "scenario_save_reload"


func timeout_seconds() -> float:
	return 240.0


func run() -> void:
	if Cmdline.user_args().get("phase", "1") == "2":
		await _phase_two()
	else:
		await _phase_one()


func _phase_one() -> void:
	_delete_save()
	var session := main().session
	var w := world()
	session.world_save = WorldSave.named(SAVE)
	session.world_save.world_seed = w.world_seed
	var d := dragon()
	check(await wait_for_landing(60.0), "The dragon should land after spawning")

	# Dig down and around for a while: 6 game seconds, and on until 8 edits
	# (a busy machine runs fewer ticks and rebuilds the hole's collision later,
	# so a wall-clock time made only 4 in a full check), at most 30 s.
	d.input.look_yaw = d.motion.yaw
	d.input.dig = true
	var start := d.global_position
	var frame_end := Engine.get_physics_frames() + 6 * Engine.physics_ticks_per_second
	var t_end := Time.get_ticks_msec() + 30000
	var yaw := d.motion.yaw
	while Time.get_ticks_msec() < t_end and (Engine.get_physics_frames() < frame_end or w.edits.edit_log.size() < 8):
		var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
		d.input.dig_target = d.dig_target_toward(d.chest() + forward * 3.0 + Vector3.DOWN * 3.0)
		d.input.move = Vector2(0.0, 0.35) if d.input.dig_target == Vector3.INF and d.global_position.distance_to(start) < 20.0 else Vector2.ZERO
		if d.global_position.distance_to(start) >= 20.0:
			yaw += 0.03
		await get_tree().physics_frame
	d.input.clear()
	check(await wait_for_landing(20.0), "The dragon should stand in its hole")
	var log := w.edits.edit_log
	check(log.size() >= 6, "Digging should have made edits (%d)" % log.size())

	# A plant near the start, dug out by command (it should not be drawn again).
	var plant := _plant_near(start)
	if plant != Vector3.INF:
		session.dig_at(DigOp.remove_sphere(plant, 2.0))
		check(log.is_dug(plant, -FloraLayer.DUG_MARGIN), "The plant's base should be in a dug hole")
	# An edit far away, where nothing is drawn: since Phase 10 (terrain in
	# full load mode) it is applied at once too.
	var far := Vector3(start.x + 2500.0, w.shape.height_at(start.x + 2500.0, start.z), start.z)
	session.dig_at(DigOp.remove_sphere(far, 3.0))
	check(log.pending_count == 0 and w.voxel_sdf(far + Vector3.DOWN) > 0.0, "An edit far from any viewer is applied at once (%d waiting)" % log.pending_count)

	var probes: Array[Vector3] = []
	for op in log.ops.slice(0, log.size() - 1):
		probes.append(op.center)
	var before := _sdf(probes)
	check(_all_air(before), "Every dug centre should be air: %s" % [before])

	# Away until the dug area unloads, then back.
	var home := d.global_position
	session.teleport_local(home + Vector3(-4000.0, 200.0, 0.0))
	var box := AABB(probes[0] - Vector3.ONE * 2.0, Vector3.ONE * 4.0)
	var unloaded := await _wait_until(func() -> bool: return not w.terrain.is_area_meshed(box, 0), 30.0)
	check(unloaded, "The dug area should lose its full detail when the dragon is far away")
	await wait_seconds(2.0)
	session.teleport_local(home)
	check(await wait_for_area(probes[0], 4.0), "The dug area should load again")
	await wait_physics_frames(10)
	var again := _sdf(probes)
	note("edits_after_unload", again)
	check(again == before, "Edits should be unchanged after unloading and loading again")
	check(await wait_for_landing(20.0), "The dragon should stand in its hole again")

	# Save.
	w.clock.time_scale = 3.0
	DebugConsole.execute("difficulty hard")
	DebugConsole.execute("setting dig_power 1.5")
	DebugConsole.execute("grow 5.5")
	check(d.stage.id == &"adolescent", "grow 5.5 makes an adolescent")
	DebugConsole.execute("setvital food 40")
	DebugConsole.execute("setvital stamina 0")
	var saved_pos := d.global_position
	var saved_time := w.clock.seconds
	var berries := session.spawn_food(FoodDef.load_by_id(&"berries"), saved_pos + Vector3(3.0, 0.2, 0.0), 0.5)
	var carcass := session.fauna.make_corpse(ContentRegistry.get_def("fauna", &"deer"), 1.2, saved_pos + Vector3(-4.0, 0.0, 0.0))
	carcass.left = 0.6
	# A farm lost an animal (Phase 25: farms.json).
	var farm := w.farm_sites().nearest(saved_pos, FarmCommands.LOOK)
	var kind := farm.layout().pens[0].kind
	session.fauna.farm_animals.herds_of(farm).died(kind)
	# Burnt land (feature/wildfire-char): a scar and a burnt plant are saved.
	var fire_field := session.fires.field
	fire_field.add_scar(saved_pos + Vector3(6.0, 0.0, 6.0), 2.2)
	fire_field.burnt["save_test_plant"] = [saved_pos + Vector3(8.0, 0.0, 0.0), 1.0, &"pine", w.clock.seconds + 3000.0, false]
	var scar_count := fire_field.scars.size()
	var msg := session.save_world()
	note("save", msg)
	check(msg.begins_with("Saved"), "Saving should work: %s" % msg)
	var r := WorldSave.read(session.world_save.dir)
	check(not r.has("error"), "The save should read back: %s" % r.get("error", ""))
	if r.has("error"):
		return

	# Load it in a second process.
	var out := out_dir.path_join("save_reload_phase2")
	DirAccess.make_dir_recursive_absolute(out)
	var expect := FileAccess.open(out.path_join("expect.txt"), FileAccess.WRITE)
	expect.store_string(var_to_str({"seed": w.world_seed, "pos": saved_pos, "time": saved_time,
			"edits": log.size(), "probes": probes, "values": before, "plant": plant, "far": far,
			"item": [berries.position, berries.left],
			"corpse": [carcass.position, carcass.left, carcass.scale, carcass.portions, carcass.rot_at],
			"farm": [String(farm.id), String(kind), session.fauna.farm_animals.herds_of(farm).count(kind)],
			"scars": scar_count}))
	expect.close()
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--",
			"--scenario=save_reload", "--phase=2", "--save=" + SAVE, "--out=" + out])
	var output := []
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	var result: Variant = JSON.parse_string(FileAccess.get_file_as_string(out.path_join("save_reload.json")))
	check(code == 0 and result is Dictionary and result["passed"], "Phase 2 (loading the save) should pass: exit %d, %s" % [code, result["failures"] if result is Dictionary else "no result"])
	if result is Dictionary:
		note("phase2", result["notes"])
	if code != 0:
		print("[save_reload] phase 2 output:\n", "\n".join(output))
	var after: Variant = WorldSave.read(session.world_save.dir).get("save")
	check(after != null and (after as WorldSave).world_seconds > saved_time, "Quitting phase 2 should have saved again")
	session.world_save = null  # do not save again when this run quits
	_delete_save()


func _phase_two() -> void:
	var expect: Dictionary = str_to_var(FileAccess.get_file_as_string(out_dir.path_join("expect.txt")))
	var session := main().session
	var w := world()
	check(session.world_save != null, "Phase 2 should run on a save")
	check(w.world_seed == expect["seed"], "The seed should come from the save")
	check(w.clock.seconds >= expect["time"], "The world time should come from the save")
	check(is_equal_approx(w.clock.time_scale, 3.0), "The time scale should come from the save")
	check(is_equal_approx(session.settings.dig_power, 1.5), "Dig power should come from the save")
	check(is_equal_approx(session.settings.hunger, 1.5) and is_equal_approx(session.settings.damage_dealt, 0.8), "The difficulty should come from the save (%s)" % session.settings.describe())
	var v := main().dragon.vitals
	note("vitals_after_load", v.describe())
	var grown := main().dragon
	note("age_after_load", grown.age_days)
	check(grown.stage.id == &"adolescent" and grown.age_days >= 5.5 and grown.age_days < 5.7, "The dragon's age should come from the save (%s, day %.3f)" % [grown.stage.id, grown.age_days])
	check(v.food.value < 41.0 and v.food.value > 35.0, "The dragon should be as hungry as when saved (%.1f)" % v.food.value)
	check(v.water.value < 100.0, "Water should not be refilled by loading")
	var fire_field := session.fires.field
	check(fire_field.scars.size() == int(expect["scars"]), "The charred ground should come from the save (%d, saved %d)" % [fire_field.scars.size(), expect["scars"]])
	check(fire_field.burnt.has("save_test_plant"), "A burnt plant should stay burnt after loading")
	check(fire_field.is_scorched(expect["pos"] + Vector3(6.0, 0.0, 6.0)), "and the grass there should still be burnt")
	var farm_expect: Array = expect["farm"]
	var farm := w.farm_sites().by_id(StringName(farm_expect[0]))
	var heads := session.fauna.farm_animals.herds_of(farm).count(StringName(farm_expect[1])) if farm != null else -1
	check(heads == int(farm_expect[2]), "The farm's lost %s should stay lost (%d, saved %d)" % [farm_expect[1], heads, farm_expect[2]])
	var items := w.items.items.values()
	check(items.size() == 2, "The food and the corpse lying about should come back (%d items)" % items.size())
	for item: FoodItem in items:
		if item.fauna == &"":
			check(item.def.id == &"berries", "The food is berries")
			check(item.position.distance_to(expect["item"][0]) < 0.01 and absf(item.left - expect["item"][1]) < 0.01, "...where it was, half eaten")
		else:
			var c: Array = expect["corpse"]
			check(item.fauna == &"deer", "The corpse is a deer's (%s)" % item.fauna)
			check(item.position.distance_to(c[0]) < 0.01 and absf(item.left - c[1]) < 0.01, "...where it was, partly eaten")
			check(absf(item.scale - c[2]) < 0.01 and absf(item.portions - c[3]) < 0.01, "...as big and as meaty as before")
			check(absf(item.rot_at - c[4]) < 0.2, "...and rots when it would have (%.1f vs %.1f)" % [item.rot_at, c[4]])
	check(w.edits.edit_log.size() == expect["edits"], "Every edit should come back (%d of %d)" % [w.edits.edit_log.size(), expect["edits"]])
	var d := main().dragon
	var pos: Vector3 = expect["pos"]
	note("spawned_at", d.global_position)
	check(d.global_position.distance_to(pos) < 0.5, "The dragon should be back where it was saved")
	dragon()
	check(await wait_for_landing(60.0), "The dragon should land in its hole (not stuck in rock)")
	check(d.global_position.distance_to(pos) < 2.0, "...and stay there (moved %.1f m)" % d.global_position.distance_to(pos))
	var probes: Array = expect["probes"]
	check(await wait_for_area(probes[0], 4.0), "The dug area should load")
	await wait_physics_frames(10)
	var values := []
	for p: Vector3 in probes:
		values.append(w.voxel_sdf(p))
	note("values", values)
	var same: bool = values.size() == (expect["values"] as Array).size()
	for i in values.size():
		same = same and absf(float(values[i]) - float(expect["values"][i])) < 0.0001
	check(same, "Every dug voxel should be as before saving")
	var plant: Vector3 = expect["plant"]
	if plant != Vector3.INF:
		check(w.edits.edit_log.is_dug(plant, -FloraLayer.DUG_MARGIN), "The dug-out plant should stay gone")
	check(w.edits.edit_log.has_pending_near(expect["far"], 1.0), "The far edit should still wait for its area")


func _plant_near(p: Vector3) -> Vector3:
	var best := Vector3.INF
	var plants := world().flora_in_cell_at(p.x, p.z)
	for id: StringName in plants:
		var list: PackedFloat32Array = plants[id]
		for i in range(0, list.size(), FloraScatter.STRIDE):
			var at := Vector3(list[i], list[i + 1], list[i + 2])
			if list[i + 4] > 0.0 and at.distance_to(p) > 8.0 and at.distance_to(p) < best.distance_to(p):
				best = at
	return best


func _sdf(points: Array[Vector3]) -> Array:
	var out := []
	for p in points:
		out.append(world().voxel_sdf(p))
	return out


func _all_air(values: Array) -> bool:
	for v: float in values:
		if v <= 0.0:
			return false
	return true


func _wait_until(condition: Callable, timeout: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await get_tree().physics_frame
	return false


func _delete_save() -> void:
	var dir := WorldSave.named(SAVE).dir
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)

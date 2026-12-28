extends GutTest

const DIR := "user://test_saves/unit"


func before_each() -> void:
	_clear()


func after_all() -> void:
	_clear()


func _clear() -> void:
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(f))


func _sample() -> WorldSave:
	var s := WorldSave.new(DIR)
	s.world_seed = 1234567
	s.settings["dig_power"] = 1.5
	s.world_seconds = 4321.5
	s.time_scale = 2.0
	s.settings["hunger"] = 0.5
	s.settings["creative"] = true
	s.players["Ann"] = {"dragon": "fire", "position": Vector3(1.5, 20.25, -300.0), "yaw": 1.25,
			"vitals": {"health": 80.0, "food": 12.5, "exhausted": true}, "xp": 321.5, "upgrades": {"tough_hide": 2}}
	var log := EditLog.new()
	for i in 50:
		log.add(DigOp.remove_sphere(Vector3(i, -i, i * 2), 1.8))
	s.edits = log.pack_range(0, log.size())
	s.farms = {"4_-2/1": {"pens": {"cow": 1}, "produce": {"cow": [0.5, 30.0]},
			"plots": [["wheat", 5, 40.5, 0, 2.0, 3]], "farmers": 2, "store": {"wheat": 8.0, "milk": 2.5}}}
	return s


func test_round_trip() -> void:
	var s := _sample()
	s.fire = {"burnt": [["p1", 1.0, 2.0, 3.0, 1.5, "pine", 5000.0, false]], "scars": [[4.0, 5.0, 2.2, 4000.0]]}
	assert_false(s.exists())
	assert_eq(s.write(), OK)
	assert_true(s.exists())
	var r := WorldSave.read(DIR)
	assert_false(r.has("error"), str(r.get("error")))
	var back: WorldSave = r["save"]
	assert_eq(back.world_seed, 1234567)
	assert_almost_eq(float(back.settings["dig_power"]), 1.5, 0.0001)
	assert_almost_eq(back.world_seconds, 4321.5, 0.0001)
	assert_almost_eq(back.time_scale, 2.0, 0.0001)
	assert_eq(back.players["Ann"]["position"], Vector3(1.5, 20.25, -300.0))
	assert_almost_eq(float(back.players["Ann"]["yaw"]), 1.25, 0.0001)
	var settings := WorldSettings.new()
	settings.from_dict(back.settings)
	assert_almost_eq(settings.hunger, 0.5, 0.0001)
	assert_true(settings.creative)
	var v := Vitals.new()
	v.from_dict(back.players["Ann"]["vitals"])
	assert_almost_eq(v.food.value, 12.5, 0.01, "vitals come back")
	assert_almost_eq(v.health.value, 80.0, 0.01)
	assert_true(v.water.is_full(), "missing stats are full")
	assert_true(v.exhausted)
	assert_almost_eq(float(back.players["Ann"]["xp"]), 321.5, 0.0001, "XP comes back")
	assert_eq(int(back.players["Ann"]["upgrades"]["tough_hide"]), 2, "upgrades come back")
	assert_eq(back.edits, s.edits, "edits come back byte for byte")
	assert_eq(EditLog.unpack_all(back.edits).size(), 50)
	assert_false(FileAccess.file_exists(DIR.path_join("world.json.tmp")), "no temporary files are left")
	assert_eq(int(back.farms["4_-2/1"]["pens"]["cow"]), 1, "farms come back")
	assert_almost_eq(float(back.farms["4_-2/1"]["produce"]["cow"][1]), 30.0, 0.0001)
	var plot := PlotState.new()
	plot.from_save(back.farms["4_-2/1"]["plots"][0])
	assert_eq([plot.crop, plot.stage, plot.cycle], [&"wheat", FieldRules.RIPE, 3], "plots come back")
	assert_almost_eq(plot.at, 40.5, 0.0001)
	assert_eq(int(back.farms["4_-2/1"]["farmers"]), 2)
	assert_almost_eq(float(back.farms["4_-2/1"]["store"]["milk"]), 2.5, 0.0001, "the store comes back")
	assert_eq((back.fire["scars"] as Array).size(), 1, "charred ground comes back")
	assert_eq(str((back.fire["burnt"] as Array)[0][0]), "p1", "burnt plants come back")


func test_a_format_1_farms_file_loads() -> void:
	assert_eq(SaveMigrations.current("farms"), 3)
	var up := SaveMigrations.upgrade("farms", {"format": 1, "farms": {"a/0": {"pens": {"cow": 2}}}})
	assert_false(up.has("error"), str(up.get("error")))
	assert_eq(int(up["data"]["farms"]["a/0"]["pens"]["cow"]), 2)


func test_a_format_2_barn_becomes_the_store() -> void:
	var up := SaveMigrations.upgrade("farms", {"format": 2, "farms": {"a/0": {"farmers": 2, "barn": {"wheat": 8}}, "b/1": {"pens": {"cow": 1}}}})
	assert_false(up.has("error"), str(up.get("error")))
	var a: Dictionary = up["data"]["farms"]["a/0"]
	assert_false(a.has("barn"), "no barn key left")
	assert_eq(int(a["store"]["wheat"]), 8, "the barn's tally is the store")
	assert_eq(int(up["data"]["format"]), 3)
	assert_false((up["data"]["farms"]["b/1"] as Dictionary).has("store"))


func test_a_save_without_farms_has_every_farm_untouched() -> void:
	var s := _sample()
	assert_eq(s.write(), OK)
	DirAccess.remove_absolute(DIR.path_join("farms.json"))
	var r := WorldSave.read(DIR)
	assert_false(r.has("error"), str(r.get("error")))
	assert_eq((r["save"] as WorldSave).farms, {})


func test_missing_settings_get_defaults() -> void:
	var s := _sample()
	s.settings = {}
	s.write()
	var back: WorldSave = WorldSave.read(DIR)["save"]
	assert_almost_eq(float(back.settings["dig_power"]), 1.0, 0.0001)


func test_refuses_newer_format() -> void:
	_sample().write()
	var f := FileAccess.open(DIR.path_join("players.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"format": 99, "players": {}}))
	f.close()
	var r := WorldSave.read(DIR)
	assert_true(r.has("error"))
	assert_string_contains(str(r.get("error")), "newer")


func test_refuses_other_generator() -> void:
	var s := _sample()
	s.generator = TerrainShape.GENERATOR_VERSION + 1
	s.write()
	var r := WorldSave.read(DIR)
	assert_string_contains(str(r.get("error", "")), "generator")


func test_damaged_edits() -> void:
	_sample().write()
	var f := FileAccess.open(DIR.path_join("edits.bin"), FileAccess.WRITE)
	f.store_buffer(PackedByteArray([1, 2, 3]))
	f.close()
	assert_string_contains(str(WorldSave.read(DIR).get("error", "")), "damaged")


func test_edits_format() -> void:
	assert_eq(SaveMigrations.current("edits"), 2, "format 2 may hold level ops")
	var s := _sample()
	var log := EditLog.new()
	log.add(DigOp.level(Vector3(1, 2, 3), 3.0))
	s.edits = log.pack_range(0, 1)
	s.write()
	var back: WorldSave = WorldSave.read(DIR)["save"]
	assert_eq(EditLog.unpack_all(back.edits)[0].kind, DigOp.Kind.LEVEL, "a level op comes back")
	var path := DIR.path_join("edits.bin")
	var bytes := FileAccess.get_file_as_bytes(path)
	bytes.encode_u16(4, 1)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	assert_false(WorldSave.read(DIR).has("error"), "a format-1 file still reads (same bytes)")
	bytes.encode_u16(4, 3)
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	assert_string_contains(str(WorldSave.read(DIR).get("error", "")), "newer", "a newer one is refused, not dropped")


func test_missing_folder() -> void:
	assert_true(WorldSave.read("user://test_saves/nothing_here").has("error"))


func test_a_human_record_round_trips() -> void:
	var s := _sample()
	s.players["Ann"]["body"] = "human"
	s.players["Ann"]["human"] = {"position": Vector3(4, 5, 6), "yaw": 0.5, "vitals": {"health": 30.0}}
	s.players["Bo"] = {"body": "human", "human": {"position": Vector3(1, 2, 3), "yaw": 0.0, "vitals": {}}}
	assert_eq(s.write(), OK)
	var back: WorldSave = WorldSave.read(DIR)["save"]
	var ann: Dictionary = back.players["Ann"]
	assert_eq(ann["body"], "human")
	assert_eq(ann["human"]["position"], Vector3(4, 5, 6))
	assert_almost_eq(float(ann["human"]["yaw"]), 0.5, 0.0001)
	assert_almost_eq(float(ann["human"]["vitals"]["health"]), 30.0, 0.01)
	assert_eq(ann["dragon"], "fire", "its dragon's life is kept beside it")
	assert_eq(back.players["Bo"]["dragon"], "", "a human who never was a dragon")
	assert_eq(back.players["Bo"]["human"]["position"], Vector3(1, 2, 3))
	var plain := _sample()
	assert_eq(plain.write(), OK)
	assert_eq(WorldSave.read(DIR)["save"].players["Ann"]["body"], "dragon", "a dragon by default")

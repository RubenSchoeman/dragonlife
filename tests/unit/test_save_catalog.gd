extends GutTest

const ROOT := "user://test_save_catalog"


func before_each() -> void:
	_wipe()
	DirAccess.make_dir_recursive_absolute(ROOT)


func after_all() -> void:
	_wipe()


func _wipe() -> void:
	for n in SaveCatalog.names(ROOT):
		SaveCatalog.delete(n, ROOT)
	var d := DirAccess.open(ROOT)
	if d != null:
		for sub in d.get_directories():
			for f in DirAccess.get_files_at(ROOT.path_join(sub)):
				DirAccess.remove_absolute(ROOT.path_join(sub).path_join(f))
			DirAccess.remove_absolute(ROOT.path_join(sub))
	DirAccess.remove_absolute(ROOT)


func _save(save_name: String, player: String, dragon: String, age: float, saved_offset: int) -> void:
	var s := WorldSave.new(ROOT.path_join(save_name))
	s.world_seed = 9
	s.player = player
	s.start_stage = "adult"
	s.players[player] = {"dragon": dragon, "position": Vector3.ZERO, "yaw": 0.0, "age_days": age, "generation": 2}
	assert_eq(s.write(), OK)
	# Saved times are made up so the order is known.
	var path := ROOT.path_join(save_name).path_join("world.json")
	var w: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	w["saved_at"] = "2026-11-%02dT10:00:00" % (10 + saved_offset)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(w))
	f.close()


func test_list_newest_first_with_summaries() -> void:
	_save("Old", "Ann", "water", 3.5, 0)
	_save("New", "Bo", "fire", 0.0, 2)
	DirAccess.make_dir_recursive_absolute(ROOT.path_join("not_a_save"))
	var list := SaveCatalog.list(ROOT)
	assert_eq(list.size(), 2, "a folder without world.json is not listed")
	assert_eq(list[0]["name"], "New")
	assert_eq(list[1]["name"], "Old")
	var old: Dictionary = list[1]
	assert_eq(old["player"], "Ann")
	assert_eq(old["dragon"], "water")
	assert_almost_eq(float(old["age_days"]), 3.5, 0.001)
	assert_eq(old["generation"], 2)
	assert_eq(old["seed"], 9)
	assert_eq(old["start_stage"], "adult")
	assert_eq(old["error"], "")
	assert_string_contains(SaveCatalog.describe(old), "3 days old")
	assert_string_contains(SaveCatalog.describe(old), "generation 2")


func test_a_save_without_its_player_uses_the_first() -> void:
	_save("Nameless", "Cy", "ice", 1.0, 0)
	var path := ROOT.path_join("Nameless").path_join("world.json")
	var w: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	w.erase("player")
	w["format"] = 2
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(w))
	f.close()
	var s := SaveCatalog.summary(ROOT.path_join("Nameless"))
	assert_eq(s["player"], "Cy")
	assert_eq(s["dragon"], "ice")


func test_damaged_save() -> void:
	_save("Broken", "Ann", "fire", 0.0, 0)
	var f := FileAccess.open(ROOT.path_join("Broken").path_join("players.json"), FileAccess.WRITE)
	f.store_string("[1, 2]")
	f.close()
	var s: Dictionary = SaveCatalog.list(ROOT)[0]
	assert_string_contains(s["error"], "damaged")
	assert_string_contains(SaveCatalog.describe(s), "Cannot be loaded")


func test_delete() -> void:
	_save("Gone", "Ann", "fire", 0.0, 0)
	_save("Kept", "Ann", "fire", 0.0, 1)
	assert_eq(SaveCatalog.delete("Gone", ROOT), OK)
	assert_false(DirAccess.dir_exists_absolute(ROOT.path_join("Gone")))
	assert_eq(SaveCatalog.names(ROOT), PackedStringArray(["Kept"]))
	assert_ne(SaveCatalog.delete("../x", ROOT), OK, "only plain names")
	assert_ne(SaveCatalog.delete("", ROOT), OK)
	assert_ne(SaveCatalog.delete("Missing", ROOT), OK)


func test_names() -> void:
	assert_eq(SaveCatalog.clean_name("  My: world/1 "), "My world1")
	assert_eq(SaveCatalog.clean_name("..hidden"), "hidden")
	assert_eq(SaveCatalog.clean_name("x".repeat(80)).length(), SaveCatalog.MAX_NAME)
	var taken := PackedStringArray(["World", "world 2"])
	assert_eq(SaveCatalog.unique_name("World", taken), "World 3")
	assert_eq(SaveCatalog.unique_name("Ember", taken), "Ember")


func test_config_for_a_save() -> void:
	_save("Mine", "Ann", "water", 4.0, 0)
	var c := SaveCatalog.config_for(SaveCatalog.summary(ROOT.path_join("Mine")))
	assert_eq(c.mode, NetConfig.Mode.SINGLEPLAYER)
	assert_eq(c.save_name, "Mine")
	assert_eq(c.player_name, "Ann")
	assert_eq(c.dragon_type, &"water")
	assert_eq(c.start_stage, &"adult")
	assert_eq(c.world_seed, 9)


func test_a_human_save_loads_as_a_human() -> void:
	_save("Soldier", "Ann", "fire", 0.0, 0)
	var path := ROOT.path_join("Soldier").path_join("players.json")
	var p: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	p["players"]["Ann"]["body"] = "human"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(p))
	f.close()
	var s := SaveCatalog.summary(ROOT.path_join("Soldier"))
	assert_eq(s["body"], "human")
	assert_eq(SaveCatalog.describe(s), "Human")
	assert_eq(SaveCatalog.config_for(s).body_kind, &"human")
	_save("Beast", "Bo", "fire", 0.0, 1)
	assert_eq(SaveCatalog.config_for(SaveCatalog.summary(ROOT.path_join("Beast"))).body_kind, &"dragon", "a dragon save loads as a dragon")

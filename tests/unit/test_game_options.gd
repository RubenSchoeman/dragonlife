extends GutTest

const DIR := "user://test_game_options"


func after_each() -> void:
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(f))
	DirAccess.remove_absolute(DIR)


func test_defaults() -> void:
	var o := GameOptions.new()
	for bus in GameOptions.BUSES:
		assert_eq(o.volume[bus], 100, bus)
	assert_eq(o.window_mode, "windowed")
	assert_eq(o.resolution, Vector2i(1280, 720), "the project's window size")
	assert_true(o.vsync)
	assert_eq(o.view_distance, 1.0)
	assert_eq(o.quality, "medium")
	assert_eq(o.player_name, "Dragon")
	assert_eq(o.autosave_ticks(), Session.AUTOSAVE_EVERY, "autosave every minute, as before options")
	assert_eq(o.terrain_distance(), 2048, "the terrain distance before options")
	assert_eq(o.lod_distance(), 64.0, "medium is the look before options")
	assert_true(o.shadows())
	assert_eq(o.problem(), "")


func test_round_trip_through_the_file() -> void:
	var o := GameOptions.new()
	o.volume["Music"] = 35
	o.volume["Effects"] = 0
	o.window_mode = "borderless"
	o.resolution = Vector2i(1920, 1080)
	o.vsync = false
	o.view_distance = 0.75
	o.quality = "high"
	o.player_name = "Ann"
	o.autosave_minutes = 10
	o.show_fps = false
	var file := DIR.path_join("options.cfg")
	assert_eq(o.write(file), OK)
	var back := GameOptions.read(file)
	assert_true(back.equals(o), "read back as written")
	assert_eq(back.autosave_ticks(), 10 * 3600)
	var cfg := ConfigFile.new()
	cfg.load(file)
	assert_eq(cfg.get_value("meta", "version"), GameOptions.VERSION, "the file has a version")


func test_missing_or_damaged_file_gives_defaults() -> void:
	assert_true(GameOptions.read(DIR.path_join("none.cfg")).equals(GameOptions.new()), "no file: defaults")
	DirAccess.make_dir_recursive_absolute(DIR)
	var f := FileAccess.open(DIR.path_join("bad.cfg"), FileAccess.WRITE)
	f.store_string("this is [not a config\n=")
	f.close()
	assert_true(GameOptions.read(DIR.path_join("bad.cfg")).equals(GameOptions.new()), "unreadable: defaults")
	assert_engine_error("parse error", "Godot reports the bad file")


func test_bad_values_keep_defaults() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", 250)
	cfg.set_value("audio", "music", "loud")
	cfg.set_value("audio", "effects", -5)
	cfg.set_value("video", "window_mode", "huge")
	cfg.set_value("video", "resolution", Vector2i(10, 10))
	cfg.set_value("video", "vsync", "yes")
	cfg.set_value("video", "view_distance", 1.3)
	cfg.set_value("video", "quality", "ultra")
	cfg.set_value("game", "player_name", "   ")
	cfg.set_value("game", "autosave_minutes", 3)
	var o := GameOptions.new()
	o.from_config(cfg)
	assert_eq(o.volume["Master"], 100, "clamped")
	assert_eq(o.volume["Music"], 100, "not a number: default")
	assert_eq(o.volume["Effects"], 0, "clamped")
	assert_eq(o.window_mode, "windowed")
	assert_eq(o.resolution, Vector2i(1280, 720))
	assert_true(o.vsync)
	assert_eq(o.view_distance, 1.25, "the nearest listed view distance")
	assert_eq(o.quality, "medium")
	assert_eq(o.player_name, "Dragon")
	assert_eq(o.autosave_minutes, 1)


func test_a_file_without_a_version_is_read() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("game", "player_name", " Bo ")
	var o := GameOptions.new()
	o.from_config(cfg)
	assert_eq(o.player_name, "Bo")


func test_volume_in_db() -> void:
	assert_eq(GameOptions.db_for(100), 0.0)
	assert_eq(GameOptions.db_for(0), GameOptions.SILENT_DB, "0 % is silent")
	assert_almost_eq(GameOptions.db_for(50), -6.02, 0.05)
	assert_true(GameOptions.db_for(5) > GameOptions.SILENT_DB)


func test_quality_and_view_distance() -> void:
	var o := GameOptions.new()
	o.quality = "low"
	assert_false(o.shadows(), "low has no shadows")
	assert_true(o.lod_distance() < 64.0)
	o.quality = "high"
	assert_eq(o.msaa(), Viewport.MSAA_2X)
	assert_true(o.lod_distance() > 64.0)
	o.view_distance = 0.5
	assert_eq(o.terrain_distance(), 1024)
	for q in GameOptions.QUALITY_LEVELS:
		assert_true(GameOptions.QUALITY.has(q), q)


func test_player_name() -> void:
	assert_eq(GameOptions.name_problem("Ann"), "")
	assert_string_contains(GameOptions.name_problem(" "), "name")
	assert_string_contains(GameOptions.name_problem("x".repeat(GameSetup.MAX_PLAYER_NAME + 1)), "long")


func test_copy_is_separate() -> void:
	var o := GameOptions.new()
	var c := o.copy()
	c.volume["Master"] = 10
	assert_eq(o.volume["Master"], 100)
	assert_false(c.equals(o))


func test_buses_are_made() -> void:
	GameOptions.ensure_buses()
	for bus in GameOptions.BUSES:
		assert_true(AudioServer.get_bus_index(bus) >= 0, bus)
	var n := AudioServer.bus_count
	GameOptions.ensure_buses()
	assert_eq(AudioServer.bus_count, n, "not made twice")


func test_fps_line() -> void:
	assert_true(GameOptions.new().show_fps, "on by default")
	assert_eq(Hud.fps_text(59.6, 1.0 / 60.0), "60 fps  16.7 ms")


func test_tree_distance_default_and_choices() -> void:
	var o := GameOptions.new()
	assert_eq(o.tree_distance, 640, "the tree distance before the option")
	assert_eq(o.tree_range(), 640)
	assert_true(GameOptions.TREE_DISTANCES.has(o.tree_distance), "the default is a choice")
	assert_eq(GameOptions.closest_tree_distance(1000.0), 960)
	assert_eq(GameOptions.closest_tree_distance(99999.0), 3072)


func test_trees_never_past_the_terrain() -> void:
	var o := GameOptions.new()
	o.tree_distance = 2048
	o.view_distance = 0.5
	assert_eq(o.tree_range(), 1024, "terrain at 50 % ends at 1024 m")
	o.view_distance = 1.0
	assert_eq(o.tree_range(), 2048)


func test_tree_distance_round_trip_and_bad_value() -> void:
	var o := GameOptions.new()
	o.tree_distance = 1280
	var file := DIR.path_join("trees.cfg")
	assert_eq(o.write(file), OK)
	assert_eq(GameOptions.read(file).tree_distance, 1280)
	var cfg := ConfigFile.new()
	cfg.load(file)
	cfg.set_value("video", "tree_distance", 1200)
	cfg.save(file)
	assert_eq(GameOptions.read(file).tree_distance, 1280, "an odd value goes to the nearest choice")
	cfg.set_value("video", "tree_distance", "far")
	cfg.save(file)
	assert_eq(GameOptions.read(file).tree_distance, 640, "a bad value keeps the default")


func test_version_1_file_keeps_its_trees() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var file := DIR.path_join("v1.cfg")
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", 1)
	cfg.set_value("video", "view_distance", 1.5)
	cfg.save(file)
	var o := GameOptions.read(file)
	assert_eq(o.view_distance, 1.5)
	assert_eq(o.tree_distance, 960, "trees went to 640 m x 150 % before")
	cfg.set_value("video", "view_distance", 0.5)
	cfg.save(file)
	assert_eq(GameOptions.read(file).tree_distance, 320, "and 640 m x 50 %")


func test_leaf_distance_choices_round_trip_and_bad_value() -> void:
	var o := GameOptions.new()
	assert_true(GameOptions.LEAF_DISTANCES.has(o.leaf_distance), "the default is a choice")
	assert_eq(GameOptions.LEAF_DISTANCES[0], 0, "leaves can be switched off")
	assert_eq(GameOptions.LEAF_DISTANCES[-1], GameOptions.TREE_DISTANCES[-1], "the last choice is every tree")
	var cfg := o.to_config()
	cfg.set_value("video", "leaf_distance", 1100)
	var read := GameOptions.new()
	read.from_config(cfg)
	assert_eq(read.leaf_distance, 1000, "an odd value goes to the nearest choice")
	cfg = read.to_config()
	cfg.set_value("video", "leaf_distance", "all")
	read = GameOptions.new()
	read.from_config(cfg)
	assert_eq(read.leaf_distance, GameOptions.BASE_LEAF_DISTANCE, "a bad value keeps the default")
	cfg.erase_section_key("video", "leaf_distance")
	read = GameOptions.new()
	read.from_config(cfg)
	assert_eq(read.leaf_distance, GameOptions.BASE_LEAF_DISTANCE, "a file from before has none")

extends GutTest


func test_seed_from_text() -> void:
	assert_eq(GameSetup.seed_from_text("42", 7), 42, "a number is used as it is")
	assert_eq(GameSetup.seed_from_text(" 42 ", 7), 42)
	var a := GameSetup.seed_from_text("dragons", 7)
	assert_eq(a, GameSetup.seed_from_text("dragons", 99), "the same text makes the same world")
	assert_ne(a, GameSetup.seed_from_text("dragon", 7), "other text another")
	assert_between(a, 1, GameSetup.SEED_RANGE)
	var r := GameSetup.seed_from_text("", 123456)
	assert_eq(r, GameSetup.seed_from_text("", 123456), "empty uses the random number")
	assert_ne(r, GameSetup.seed_from_text("", 654321))
	assert_between(GameSetup.seed_from_text("", -5), 1, GameSetup.SEED_RANGE, "kept positive")


func test_problems() -> void:
	var g := GameSetup.new()
	assert_eq(g.problem(), "", "the defaults start a game")
	g.world_name = " /:* "
	assert_string_contains(g.problem(), "world a name")
	g.world_name = "Ember"
	g.player_name = "  "
	assert_string_contains(g.problem(), "dragon a name")
	g.player_name = "x".repeat(GameSetup.MAX_PLAYER_NAME + 1)
	assert_string_contains(g.problem(), "too long")
	g.player_name = "Ann"
	g.dragon_type = &"nope"
	assert_string_contains(g.problem(), "dragon type")
	g.dragon_type = &"water"
	g.start_stage = &"juvenile"
	assert_string_contains(g.problem(), "start")
	g.start_stage = &"adult"
	g.difficulty = "brutal"
	assert_string_contains(g.problem(), "difficulty")


func test_config() -> void:
	var g := GameSetup.new()
	g.world_name = " Ember "
	g.seed_text = "77"
	g.player_name = " Ann "
	g.dragon_type = &"water"
	g.start_stage = &"adult"
	g.creative = true
	g.difficulty = "hard"
	var c := g.to_config(PackedStringArray(["ember", "Other"]), 5)
	assert_eq(c.mode, NetConfig.Mode.SINGLEPLAYER)
	assert_eq(c.save_name, "Ember 2", "a free folder name")
	assert_eq(c.world_seed, 77)
	assert_eq(c.player_name, "Ann")
	assert_eq(c.dragon_type, &"water")
	assert_eq(c.start_stage, &"adult")
	var s := WorldSettings.new()
	s.from_dict(c.world_settings)
	assert_eq(s.preset_name(), "hard")
	assert_true(s.creative)
	assert_eq(c.given.size(), 0, "the save decides nothing it does not have")


func test_survival_normal_is_the_default_world() -> void:
	var s := WorldSettings.new()
	s.from_dict(GameSetup.new().world_settings())
	assert_eq(s.to_dict(), WorldSettings.new().to_dict())


func test_host_choice() -> void:
	var g := GameSetup.new()
	assert_eq(g.to_config(PackedStringArray(), 1).mode, NetConfig.Mode.SINGLEPLAYER, "alone by default")
	g.host = true
	var c := g.to_config(PackedStringArray(), 1)
	assert_eq(c.mode, NetConfig.Mode.HOST, "hosted")
	assert_eq(c.port, NetConfig.DEFAULT_PORT, "on the default port when none is typed")
	g.port_text = "25010"
	assert_eq(g.to_config(PackedStringArray(), 1).port, 25010)
	g.port_text = "70000"
	assert_string_contains(g.problem(), "port")
	g.host = false
	assert_eq(g.problem(), "", "the port does not matter when playing alone")
	var loaded := GameSetup.apply_host(NetConfig.new(), true, "")
	assert_eq(loaded.mode, NetConfig.Mode.HOST, "a loaded save can be hosted")


func test_play_as() -> void:
	var g := GameSetup.new()
	assert_eq(g.body_kind, &"dragon")
	g.body_kind = &"human"
	assert_eq(g.problem(), "")
	assert_eq(g.to_config(PackedStringArray(), 5).body_kind, &"human")
	g.body_kind = &"elf"
	assert_string_contains(g.problem(), "Unknown body")
	var j := JoinSetup.new()
	j.address_text = "10.0.0.2"
	j.body_kind = &"human"
	assert_eq(j.problem(), "")
	assert_eq(j.to_config().body_kind, &"human")

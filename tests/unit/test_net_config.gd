extends GutTest


func _config(args: Array) -> NetConfig:
	return NetConfig.from_args(Cmdline.parse(PackedStringArray(args)))


func test_no_args_is_singleplayer() -> void:
	var c := _config([])
	assert_eq(c.mode, NetConfig.Mode.SINGLEPLAYER)
	assert_true(c.is_server())
	assert_true(c.has_local_player())
	assert_eq(c.error, "")


func test_host_with_and_without_port() -> void:
	assert_eq(_config(["--host"]).port, NetConfig.DEFAULT_PORT)
	var c := _config(["--host=25000", "--seed=7", "--name=Ann"])
	assert_eq(c.mode, NetConfig.Mode.HOST)
	assert_eq(c.port, 25000)
	assert_eq(c.world_seed, 7)
	assert_eq(c.player_name, "Ann")
	assert_true(c.has_local_player())


func test_dedicated_server_has_no_local_player() -> void:
	var c := _config(["--server=24600"])
	assert_eq(c.mode, NetConfig.Mode.DEDICATED)
	assert_true(c.is_server())
	assert_false(c.has_local_player())
	assert_eq(c.port, 24600)


func test_connect_parses_address_and_port() -> void:
	var c := _config(["--connect=10.0.0.5:25001", "--dragon=fire"])
	assert_eq(c.mode, NetConfig.Mode.CLIENT)
	assert_false(c.is_server())
	assert_eq(c.address, "10.0.0.5")
	assert_eq(c.port, 25001)
	assert_eq(c.dragon_type, &"fire")
	assert_eq(_config(["--connect=example.org"]).port, NetConfig.DEFAULT_PORT)


func test_errors() -> void:
	assert_ne(_config(["--connect"]).error, "", "connect needs an address")
	assert_ne(_config(["--host", "--connect=1.2.3.4"]).error, "", "only one mode")
	assert_ne(_config(["--host=99999"]).error, "", "port out of range")
	assert_ne(_config(["--port=abc"]).error, "", "port not a number")


func test_save_name() -> void:
	assert_eq(_config([]).save_name, "seed1", "normal runs save, one folder per seed")
	assert_eq(_config(["--seed=5"]).save_name, "seed5")
	assert_eq(_config(["--save=castle"]).save_name, "castle")
	assert_eq(_config(["--nosave"]).save_name, "")
	assert_eq(_config(["--scenario=dig"]).save_name, "", "scenarios start fresh")
	assert_eq(_config(["--scenario=dig", "--save=t1"]).save_name, "t1")
	assert_ne(_config(["--save=a/b"]).error, "", "no paths in save names")


func test_start_stage() -> void:
	assert_eq(_config([]).start_stage, &"egg", "new players start as eggs")
	assert_eq(_config(["--start=adult"]).start_stage, &"adult")
	assert_eq(Scenario.start_stage_of(Scenario.path_of("dig")), &"adult", "scenarios start as adults")
	assert_eq(Scenario.start_stage_of(Scenario.path_of("new_game")), &"egg", "unless they say otherwise")


func test_menu_only_without_game_arguments() -> void:
	assert_true(NetConfig.wants_menu({}), "nothing typed: the menu")
	assert_true(NetConfig.wants_menu({"out": "x", "port": "25000"}), "not game arguments")
	for key in ["host", "server", "connect", "scenario", "seed", "save", "nosave", "dragon", "start", "name"]:
		assert_false(NetConfig.wants_menu({key: "true"}), "--%s starts a game" % key)


func test_given_lists_the_typed_keys() -> void:
	var c := _config(["--seed=3", "--dragon=water"])
	assert_true(c.was_given("dragon"))
	assert_true(c.was_given("seed"))
	assert_false(c.was_given("start"))
	assert_eq(NetConfig.new().given.size(), 0, "a menu's config has none")


func test_body_kind() -> void:
	assert_eq(_config([]).body_kind, &"dragon", "players are dragons by default")
	assert_eq(_config(["--body=human"]).body_kind, &"human")
	assert_false(_config(["--body=elf"]).error.is_empty(), "an unknown body is an error")
	assert_eq(Scenario.body_of(Scenario.path_of("dig")), &"dragon")
	assert_eq(Scenario.body_of(Scenario.path_of("human_walk")), &"human", "a scenario may play a human")

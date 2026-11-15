extends GutTest


func test_address_parsing() -> void:
	var a := NetConfig.parse_address(" 10.0.0.5 ")
	assert_eq(a["address"], "10.0.0.5")
	assert_eq(a["port"], NetConfig.DEFAULT_PORT, "the default port when none is given")
	assert_eq(a["error"], "")
	a = NetConfig.parse_address("example.org:25001")
	assert_eq(a["address"], "example.org")
	assert_eq(a["port"], 25001)
	a = NetConfig.parse_address("[::1]:25002")
	assert_eq(a["address"], "::1")
	assert_eq(a["port"], 25002)
	assert_eq(NetConfig.parse_address("::1")["error"], "", "a bare IPv6 address")
	assert_string_contains(NetConfig.parse_address("")["error"], "address")
	assert_string_contains(NetConfig.parse_address("host:")["error"], "port")
	assert_string_contains(NetConfig.parse_address("host:99999")["error"], "port")
	assert_string_contains(NetConfig.parse_address("host:abc")["error"], "port")
	assert_string_contains(NetConfig.parse_address(":25000")["error"], "address")
	assert_string_contains(NetConfig.parse_address("a b")["error"], "address")


func test_port_from_text() -> void:
	assert_eq(NetConfig.port_from_text(""), NetConfig.DEFAULT_PORT)
	assert_eq(NetConfig.port_from_text(" 1 "), 1)
	assert_eq(NetConfig.port_from_text("65535"), 65535)
	assert_eq(NetConfig.port_from_text("0"), -1)
	assert_eq(NetConfig.port_from_text("x"), -1)


func test_join_config() -> void:
	var j := JoinSetup.new()
	j.address_text = "192.168.1.20:24600"
	j.player_name = " Bo "
	j.dragon_type = &"water"
	assert_eq(j.problem(), "")
	var c := j.to_config()
	assert_eq(c.mode, NetConfig.Mode.CLIENT)
	assert_false(c.is_server())
	assert_eq(c.address, "192.168.1.20")
	assert_eq(c.port, 24600)
	assert_eq(c.player_name, "Bo")
	assert_eq(c.dragon_type, &"water")
	assert_eq(c.save_name, "", "a client saves nothing")


func test_join_problems() -> void:
	var j := JoinSetup.new()
	assert_string_contains(j.problem(), "address")
	j.address_text = "127.0.0.1"
	assert_eq(j.problem(), "")
	j.player_name = ""
	assert_string_contains(j.problem(), "name")
	j.player_name = "x".repeat(GameSetup.MAX_PLAYER_NAME + 1)
	assert_string_contains(j.problem(), "too long")
	j.player_name = "Bo"
	j.dragon_type = &"nope"
	assert_string_contains(j.problem(), "dragon type")

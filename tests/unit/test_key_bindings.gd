extends GutTest
## KeyBindings: overrides on top of InputDefaults, swaps, the flap/ascend
## group, options.cfg, the InputMap.


func after_each() -> void:
	KeyBindings.new().apply()


func test_defaults_are_input_defaults() -> void:
	var k := KeyBindings.new()
	assert_eq(k.binding_of("dig"), KEY_E)
	assert_eq(k.binding_of("bite"), -MOUSE_BUTTON_LEFT)
	assert_eq(k.conflicts(), [], "the defaults share no key except on purpose")


func test_every_action_is_listed_except_ascend() -> void:
	var listed := KeyBindings.listed()
	for action in InputDefaults.actions():
		if action == "ascend":
			assert_false(listed.has(action))
		else:
			assert_true(listed.has(action), "%s is on the Controls page" % action)
	assert_eq(listed.size(), InputDefaults.actions().size() - 1)


func test_rebind_to_a_free_key() -> void:
	var k := KeyBindings.new()
	assert_eq(k.rebind("dig", KEY_J), PackedStringArray())
	assert_eq(k.binding_of("dig"), KEY_J)
	assert_eq(k.overrides, {"dig": KEY_J})


func test_rebind_to_a_used_key_swaps() -> void:
	var k := KeyBindings.new()
	assert_eq(k.rebind("dig", KEY_F), PackedStringArray(["eat"]))
	assert_eq(k.binding_of("dig"), KEY_F)
	assert_eq(k.binding_of("eat"), KEY_E)
	assert_eq(k.conflicts(), [])


func test_back_to_the_default_drops_the_override() -> void:
	var k := KeyBindings.new()
	k.rebind("dig", KEY_F)
	k.rebind("dig", KEY_E)
	assert_eq(k.overrides, {}, "both are back to their defaults")


func test_flap_and_ascend_move_together() -> void:
	var k := KeyBindings.new()
	k.rebind("flap", KEY_V)
	assert_eq(k.binding_of("flap"), KEY_V)
	assert_eq(k.binding_of("ascend"), KEY_V)
	# Diving on Space swaps with both.
	assert_eq(k.rebind("descend", KEY_V), PackedStringArray(["flap", "ascend"]))
	assert_eq(k.binding_of("descend"), KEY_V)
	assert_eq(k.binding_of("flap"), KEY_C)
	assert_eq(k.binding_of("ascend"), KEY_C)
	assert_eq(k.conflicts(), [])


func test_mouse_buttons_and_keys_swap() -> void:
	var k := KeyBindings.new()
	assert_eq(k.rebind("ability", -MOUSE_BUTTON_RIGHT), PackedStringArray(["claw"]))
	assert_eq(k.binding_of("claw"), KEY_Q)
	assert_eq(k.binding_of("ability"), -MOUSE_BUTTON_RIGHT)


func test_escape_and_unknown_things_cannot_be_bound() -> void:
	var k := KeyBindings.new()
	assert_eq(k.rebind("dig", KEY_ESCAPE), PackedStringArray())
	assert_eq(k.rebind("dig", 0), PackedStringArray())
	assert_eq(k.rebind("dig", -99), PackedStringArray())
	assert_eq(k.rebind("no_such_action", KEY_G), PackedStringArray())
	assert_eq(k.overrides, {})


func test_reset() -> void:
	var k := KeyBindings.new()
	k.rebind("dig", KEY_J)
	k.reset()
	assert_eq(k.binding_of("dig"), KEY_E)


func test_names_read_back() -> void:
	for action in InputDefaults.actions():
		var b := KeyBindings.default_of(action)
		assert_eq(KeyBindings.parse(KeyBindings.name_of(b)), b, "%s: %s" % [action, KeyBindings.name_of(b)])
	assert_eq(KeyBindings.name_of(KEY_SPACE), "Space")
	assert_eq(KeyBindings.name_of(-MOUSE_BUTTON_LEFT), "Left mouse")
	assert_eq(KeyBindings.parse("Wheel up"), -MOUSE_BUTTON_WHEEL_UP)
	assert_eq(KeyBindings.parse(""), 0)
	assert_eq(KeyBindings.shown(KEY_BRACKETRIGHT), "]")
	assert_eq(KeyBindings.shown(KEY_G), "G")


func test_events() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_G
	key.pressed = true
	assert_eq(KeyBindings.from_event(key), KEY_G)
	key.echo = true
	assert_eq(KeyBindings.from_event(key), 0, "a repeat is not a press")
	var up := InputEventKey.new()
	up.physical_keycode = KEY_G
	assert_eq(KeyBindings.from_event(up), 0, "a release is not a press")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_MIDDLE
	click.pressed = true
	assert_eq(KeyBindings.from_event(click), -MOUSE_BUTTON_MIDDLE)
	assert_eq(KeyBindings.from_event(InputEventMouseMotion.new()), 0)


func test_saved_in_options() -> void:
	var o := GameOptions.new()
	o.keys.rebind("dig", KEY_F)
	o.keys.rebind("flap", -MOUSE_BUTTON_MIDDLE)
	var cfg := o.to_config()
	assert_eq(cfg.get_value("keys", "dig"), "F")
	assert_eq(cfg.get_value("keys", "eat"), "E")
	assert_eq(cfg.get_value("keys", "flap"), "Middle mouse")
	var back := GameOptions.new()
	back.from_config(cfg)
	assert_eq(back.keys.overrides, o.keys.overrides)
	assert_true(back.equals(o))
	assert_false(GameOptions.new().equals(o), "keys count in equals")
	assert_false(GameOptions.new().to_config().has_section("keys"), "no section without overrides")


func test_a_bad_keys_section_is_skipped() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("keys", "dig", "J")
	cfg.set_value("keys", "no_such_action", "H")
	cfg.set_value("keys", "eat", "NotAKey")
	cfg.set_value("keys", "nest", 5)
	cfg.set_value("keys", "claw", "Escape")
	var k := KeyBindings.new()
	k.read_from(cfg)
	assert_eq(k.overrides, {"dig": KEY_J})


func test_the_old_display_binding_is_read_as_target() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("keys", "display", "T")
	var k := KeyBindings.new()
	k.read_from(cfg)
	assert_eq(k.binding_of("target"), KEY_T, "R was the courtship display, now the target key")


func test_a_key_the_player_had_used_keeps_its_action() -> void:
	# Files from before the call wheel (T): it takes a key that came free.
	var cfg := ConfigFile.new()
	cfg.set_value("keys", "gust", "T")
	var k := KeyBindings.new()
	k.read_from(cfg)
	assert_eq(k.binding_of("gust"), KEY_T)
	assert_eq(k.binding_of("call_wheel"), KEY_V)
	cfg.set_value("keys", "tail", "V")
	k.read_from(cfg)
	assert_eq(k.binding_of("tail"), KEY_V)
	assert_eq(k.binding_of("call_wheel"), KEY_Z, "V is taken too: the next free one")
	assert_eq(k.conflicts(), [])


func test_a_group_is_read_as_one() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("keys", "flap", "B")
	var k := KeyBindings.new()
	k.read_from(cfg)
	assert_eq(k.binding_of("ascend"), KEY_B)


func test_shared_keys_in_the_file_fall_back_to_the_defaults() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("keys", "dig", "F")  # eat keeps F
	var k := KeyBindings.new()
	k.read_from(cfg)
	assert_eq(k.overrides, {})
	assert_push_warning("share keys")


func test_apply_writes_the_input_map() -> void:
	var k := KeyBindings.new()
	k.rebind("dig", KEY_F)
	k.rebind("bite", KEY_B)
	k.apply()
	var events := InputMap.action_get_events("dig")
	assert_eq(events.size(), 1)
	assert_eq(KeyBindings.of_event(events[0]), KEY_F)
	assert_eq(KeyBindings.of_event(InputMap.action_get_events("eat")[0]), KEY_E)
	assert_eq(InputDefaults.key_name("bite"), "B")
	KeyBindings.new().apply()
	assert_eq(InputDefaults.key_name("dig"), "E", "the defaults again")
	assert_eq(InputDefaults.key_name("bite"), "Left mouse")

extends GutTest
## All player input goes through InputMap actions (rebindable in Phase 12).


func test_every_default_action_exists_with_a_binding() -> void:
	InputDefaults.apply()
	for action in InputDefaults.actions():
		assert_true(InputMap.has_action(action), "action %s" % action)
		assert_gt(InputMap.action_get_events(action).size(), 0, "binding for %s" % action)


func test_applying_twice_does_not_duplicate_bindings() -> void:
	InputDefaults.apply()
	InputDefaults.apply()
	assert_eq(InputMap.action_get_events("flap").size(), 1)


func test_the_dragon_controls_have_actions() -> void:
	var actions := InputDefaults.actions()
	for action: String in ["move_forward", "move_back", "move_left", "move_right", "sprint", "flap", "descend", "zoom_in", "zoom_out", "toggle_freecam"]:
		assert_has(actions, action)


func test_no_game_code_reads_keys_directly() -> void:
	var offenders := PackedStringArray()
	_scan("res://src", offenders)
	assert_eq(offenders, PackedStringArray(), "use InputMap actions; keys belong in input_defaults.gd and key_bindings.gd")


func _scan(dir_path: String, offenders: PackedStringArray) -> void:
	for dir in DirAccess.get_directories_at(dir_path):
		_scan(dir_path.path_join(dir), offenders)
	for file in DirAccess.get_files_at(dir_path):
		if not file.ends_with(".gd") or file in ["input_defaults.gd", "key_bindings.gd"]:
			continue
		var path := dir_path.path_join(file)
		var text := FileAccess.get_file_as_string(path)
		for banned: String in ["KEY_", "MOUSE_BUTTON_", "is_key_pressed", "is_physical_key_pressed", "is_mouse_button_pressed", "InputEventKey", ".keycode"]:
			if text.contains(banned):
				offenders.append("%s: %s" % [path, banned])

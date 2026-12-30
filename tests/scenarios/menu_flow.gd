extends Scenario
## Phase 12 task 5: the whole way, through the controls a player uses. The
## start menu's Options → Controls: rebind keys (a free key, a key another
## action had — swapped —, flap with ascend, Esc cancels), Apply writes them
## to options.cfg and the InputMap. A new game: the dragon digs on the new
## key. Esc → pause → Options shows them; Reset to defaults then Back keeps
## them. Main menu → Load → the same dragon, the keys still bound → Main
## menu → Delete. Real renderer: `tools/screenshot.sh menu_flow` (controls,
## game, loaded).
const TAGS := ["visual"]

const MENU := true
const WORLD := "Scenario Flow"
const FILE := "user://scenario_menu_flow/options.cfg"


func timeout_seconds() -> float:
	return 150.0


func run() -> void:
	SaveCatalog.delete(WORLD)
	GameOptions.path = FILE
	DirAccess.remove_absolute(FILE)
	await _run()
	if main() != null and main().session != null:
		main().leave_game("")
		await wait_frames(10)
	# Back to the defaults (and the default keys) for whatever runs next.
	GameOptions.set_active(GameOptions.new())
	GameOptions.active().apply_engine(get_viewport())
	DirAccess.remove_absolute(FILE)
	DirAccess.remove_absolute(FILE.get_base_dir())
	GameOptions.path = GameOptions.PATH
	SaveCatalog.delete(WORLD)


func _run() -> void:
	var menu := main().start_menu
	check(menu != null, "the game starts at the start menu")
	if menu == null:
		return

	# Options → Controls.
	(menu.find_child("OptionsButton", true, false) as Button).pressed.emit()
	check(UiSounds.clicks >= 1, "A button clicks (%d)" % UiSounds.clicks)
	var screen := menu.options
	check(screen.is_open() and screen.tab() == "General", "Options opens on General")
	(screen.find_child("ControlsTab", true, false) as Button).pressed.emit()
	check(screen.tab() == "Controls", "the Controls tab shows the keys")
	for action in KeyBindings.listed():
		var b := screen.find_child("Key_" + action, true, false) as Button
		check(b != null and b.text == InputDefaults.key_name(action), "%s shows %s" % [action, b.text if b != null else "?"])
	check(screen.find_child("ResetKeysButton", true, false) != null, "it has Reset to defaults")

	# A free key.
	var dig := screen.find_child("Key_dig", true, false) as Button
	dig.pressed.emit()
	check(screen.waiting() == "dig" and dig.text.begins_with("Press"), "clicking Dig waits for a key")
	_press_key(KEY_G)
	await wait_frames(2)
	check(screen.waiting() == "" and dig.text == "G", "pressing G binds it: %s" % dig.text)
	# Esc cancels.
	var eat := screen.find_child("Key_eat", true, false) as Button
	eat.pressed.emit()
	_action("ui_cancel")
	await wait_frames(2)
	check(screen.waiting() == "" and eat.text == "F", "Esc cancels (Eat stays F)")
	check(screen.is_open(), "and does not close Options")
	# A key another action has: swapped.
	eat.pressed.emit()
	_press_key(KEY_G)
	await wait_frames(2)
	check(eat.text == "G" and dig.text == "F", "Eat on G swaps with Dig (now F)")
	var status := (screen.find_child("Status", true, false) as Label).text
	check(status.contains("%s now has F" % KeyBindings.LABELS["dig"]), "and says so: %s" % status)
	# Flap takes ascend along; a mouse button.
	(screen.find_child("Key_flap", true, false) as Button).pressed.emit()
	_press_key(KEY_V)
	await wait_frames(2)
	(screen.find_child("Key_ability", true, false) as Button).pressed.emit()
	_press_button(MOUSE_BUTTON_MIDDLE)
	await wait_frames(2)
	check((screen.find_child("Key_ability", true, false) as Button).text == "Middle mouse", "a mouse button can be bound")
	check(InputDefaults.key_name("dig") == "E", "nothing is in use before Apply")
	await screenshot("controls")
	(screen.find_child("ApplyButton", true, false) as Button).pressed.emit()
	_check_keys("after Apply")
	check(GameOptions.read(FILE).keys.overrides == GameOptions.active().keys.overrides, "options.cfg has the keys")
	screen.back()
	check(menu.page() == "Main", "Back to the main page")

	# A new game.
	menu.open_new_game()
	var setup := menu.setup()
	setup.world_name = WORLD
	setup.seed_text = "21"
	setup.player_name = "Flo"
	setup.dragon_type = &"water"
	setup.start_stage = &"adult"
	menu.fill(setup)
	(menu.find_child("StartButton", true, false) as Button).pressed.emit()
	await wait_frames(3)
	var m := main()
	check(m.session != null and m.dragon != null, "the game starts")
	if m.session == null or m.dragon == null:
		return
	check(await wait_for_landing(60.0), "the dragon lands")
	check(m.dragon.species.id == &"water", "a water dragon")
	_press_key(KEY_F)
	await wait_physics_frames(3)
	check(Input.is_action_pressed("dig") and m.dragon.input.dig, "F digs now")
	check(not m.dragon.input.eat, "and does not eat")
	_press_key(KEY_F, false)
	await wait_physics_frames(3)
	check(not m.dragon.input.dig, "letting go stops")
	await screenshot("game")

	# Esc → pause → Options → Controls.
	_action("ui_cancel")
	await wait_frames(3)
	var pause := m.pause_menu
	check(pause.is_open() and m.get_tree().paused, "Esc pauses")
	(pause.find_child("OptionsButton", true, false) as Button).pressed.emit()
	(pause.options.find_child("ControlsTab", true, false) as Button).pressed.emit()
	check((pause.options.find_child("Key_dig", true, false) as Button).text == "F", "the pause menu's Options show the keys in use")
	(pause.options.find_child("ResetKeysButton", true, false) as Button).pressed.emit()
	check((pause.options.find_child("Key_dig", true, false) as Button).text == "E", "Reset to defaults shows the defaults")
	(pause.options.find_child("BackButton", true, false) as Button).pressed.emit()
	check(pause.is_open() and not pause.options.is_open(), "Back to the pause menu")
	_check_keys("after Reset and Back")

	# Main menu → Load.
	var where := m.dragon.global_position
	var old := m.get_instance_id()
	(pause.find_child("MainMenuButton", true, false) as Button).pressed.emit()
	menu = await _menu_after(old, 10.0)
	check(menu != null, "Main menu goes back to the start menu")
	if menu == null:
		return
	(menu.find_child("LoadButton", true, false) as Button).pressed.emit()
	check(menu.page() == "Load" and menu.listed_saves().has(WORLD), "Load lists the world")
	(_row(menu, WORLD).find_child("PlayButton", true, false) as Button).pressed.emit()
	await wait_frames(3)
	m = main()
	check(m.session != null and m.dragon != null, "the world loads")
	if m.session == null or m.dragon == null:
		return
	check(m.dragon.species.id == &"water" and m.session.config.player_name == "Flo", "the same water dragon, as Flo")
	check(m.dragon.global_position.distance_to(where) < 3.0, "where it was left (%.1f m)" % m.dragon.global_position.distance_to(where))
	_check_keys("in the loaded game")
	await screenshot("loaded")

	# Main menu → Delete.
	m.pause_menu.open()
	old = m.get_instance_id()
	(m.pause_menu.find_child("MainMenuButton", true, false) as Button).pressed.emit()
	menu = await _menu_after(old, 10.0)
	check(menu != null, "back at the start menu")
	if menu == null:
		return
	menu.open_load()
	(_row(menu, WORLD).find_child("DeleteButton", true, false) as Button).pressed.emit()
	check(menu.page() == "Confirm", "Delete asks first")
	(menu.find_child("Confirm", true, false).find_child("DeleteButton", true, false) as Button).pressed.emit()
	check(not menu.listed_saves().has(WORLD), "the world is gone from the list")
	check(not DirAccess.dir_exists_absolute(WorldSave.SAVES_DIR.path_join(WORLD)), "and from the disk")


## The applied keys: Dig F, Eat G (swapped), Flap and Ascend V, Ability on
## the middle button; the others as they were.
func _check_keys(when: String) -> void:
	check(InputDefaults.key_name("dig") == "F" and InputDefaults.key_name("eat") == "G", "%s: Dig F, Eat G" % when)
	check(InputDefaults.key_name("flap") == "V" and InputDefaults.key_name("ascend") == "V", "%s: Flap and Ascend V" % when)
	check(InputDefaults.key_name("ability") == "Middle mouse", "%s: Ability on the middle button" % when)
	check(InputDefaults.key_name("descend") == "C" and InputDefaults.key_name("upgrades") == "U", "%s: the others as they were" % when)


func _press_key(code: Key, pressed: bool = true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)


func _press_button(index: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = true
	Input.parse_input_event(event)
	var up := event.duplicate() as InputEventMouseButton
	up.pressed = false
	Input.parse_input_event(up)


func _action(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)


func _menu_after(old_id: int, seconds: float) -> StartMenu:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		await wait_frames(2)
		var m := main()
		if m != null and m.get_instance_id() != old_id and m.start_menu != null and m.start_menu.is_node_ready():
			return m.start_menu
	return null


func _row(menu: StartMenu, save_name: String) -> Control:
	for r in menu.find_child("Rows", true, false).get_children():
		if not r.is_queued_for_deletion() and r.get_meta("save") == save_name:
			return r
	check(false, "no row for %s" % save_name)
	return Control.new()

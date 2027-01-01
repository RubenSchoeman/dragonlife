extends Scenario
## Phase 12 task 4: the Options screen. From the start menu: Back drops what
## was changed, Apply writes options.cfg and applies it (audio buses, the
## name New game and Join start with); a bad name is refused. In a game,
## from the pause menu: Esc goes back to the pause menu, Apply changes the
## autosave and (with a renderer) the view distance, shadows and detail.
## Real renderer: `tools/screenshot.sh options` (start, pause).
const TAGS := ["visual"]

const MENU := true
const WORLD := "Scenario Options"
const FILE := "user://scenario_options/options.cfg"


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	SaveCatalog.delete(WORLD)
	GameOptions.path = FILE
	DirAccess.remove_absolute(FILE)
	await _run()
	# Leave the game, so it does not save again on exit.
	if main() != null and main().session != null:
		main().leave_game("")
		await wait_frames(10)
	# Back to the defaults for whatever runs next.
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
	var button := menu.find_child("OptionsButton", true, false) as Button
	check(button != null, "the start menu has Options")
	button.pressed.emit()
	var screen := menu.options
	check(screen.is_open() and menu.page() == "Options", "Options opens over the menu")
	for c in ["VolumeMasterSlider", "VolumeMusicSlider", "VolumeEffectsSlider", "WindowMode", "Resolution", "Vsync",
			"ViewDistance", "TreeDistance", "LeafDistance", "Quality", "PlayerName", "Autosave", "ApplyButton", "BackButton"]:
		check(screen.find_child(c, true, false) != null, "it has %s" % c)
	check(screen.edited().equals(GameOptions.active()), "it shows the options in use")
	await wait_frames(3)
	var apply_button := screen.find_child("ApplyButton", true, false) as Button
	if not is_headless():  # headless the window is 64 px
		check(get_viewport().get_visible_rect().encloses(apply_button.get_global_rect()), "Apply is on the screen (%s)" % apply_button.get_global_rect())

	# Back drops the changes.
	var wanted := GameOptions.active().copy()
	wanted.volume["Music"] = 40
	wanted.volume["Effects"] = 0
	wanted.view_distance = 0.75
	wanted.tree_distance = 960
	wanted.leaf_distance = 250
	wanted.quality = "low"
	wanted.player_name = "Opal"
	wanted.autosave_minutes = 5
	screen.fill(wanted)
	check(screen.edited().equals(wanted), "the controls take the values")
	await screenshot("start")
	(screen.find_child("BackButton", true, false) as Button).pressed.emit()
	check(not screen.is_open() and menu.page() == "Main", "Back returns to the main page")
	check(GameOptions.active().equals(GameOptions.new()), "nothing was applied")
	check(not FileAccess.file_exists(FILE), "nothing was written")
	button.pressed.emit()
	check(screen.edited().equals(GameOptions.new()), "opened again it shows the old values")

	# A bad name is refused.
	var bad := wanted.copy()
	bad.player_name = "  "
	screen.fill(bad)
	var why := screen.apply()
	check(why.contains("name"), "an empty name is refused: %s" % why)
	check(not FileAccess.file_exists(FILE), "and not written")

	# Apply keeps them.
	screen.fill(wanted)
	(screen.find_child("ApplyButton", true, false) as Button).pressed.emit()
	check(GameOptions.active().equals(wanted), "Apply makes them the options in use")
	check(FileAccess.file_exists(FILE) and GameOptions.read(FILE).equals(wanted), "and writes options.cfg")
	check((screen.find_child("Status", true, false) as Label).text == "Applied", "and says so")
	var music := AudioServer.get_bus_index("Music")
	var effects := AudioServer.get_bus_index("Effects")
	check(music >= 0 and effects >= 0, "the Music and Effects buses exist")
	check(absf(AudioServer.get_bus_volume_db(music) - GameOptions.db_for(40)) < 0.01,
			"Music is at 40 %% (%.1f dB)" % AudioServer.get_bus_volume_db(music))
	check(AudioServer.is_bus_mute(effects), "Effects at 0 % is muted")
	screen.back()
	menu.open_new_game()
	check(menu.setup().player_name == "Opal", "New game starts with the name from the options")
	check(menu.join_setup().player_name == "Opal", "and Join")

	# A game started now uses them.
	var setup := menu.setup()
	setup.world_name = WORLD
	setup.seed_text = "11"
	setup.start_stage = &"adult"
	menu.fill(setup)
	(menu.find_child("StartButton", true, false) as Button).pressed.emit()
	await wait_frames(3)
	var m := main()
	var session := m.session
	check(session != null and m.dragon != null, "the game starts")
	if session == null or m.dragon == null:
		return
	check(session.autosave_every == 5 * 60 * 60, "autosave every 5 minutes (%d ticks)" % session.autosave_every)
	_check_picture(m.world, wanted)
	check(await wait_for_landing(60.0), "the dragon lands")

	# From the pause menu.
	var pause := m.pause_menu
	pause.open()
	var options_button := pause.find_child("OptionsButton", true, false) as Button
	check(not options_button.disabled, "the pause menu's Options can be pressed")
	options_button.pressed.emit()
	check(pause.options.is_open(), "it opens the Options screen")
	check(not (pause.get_node("Back/Panel") as Control).visible, "in place of the pause menu's buttons")
	check(pause.options.edited().equals(wanted), "showing the options in use")
	await screenshot("pause")
	_key("ui_cancel")
	await wait_frames(3)
	check(not pause.options.is_open() and pause.is_open(), "Esc goes back to the pause menu, still open")
	check((pause.get_node("Back/Panel") as Control).visible, "its buttons are back")
	check(m.get_tree().paused, "still paused")

	options_button.pressed.emit()
	var later := wanted.copy()
	later.autosave_minutes = 0
	later.view_distance = 1.0
	later.tree_distance = 1280
	later.leaf_distance = 3072
	later.quality = "high"
	pause.options.fill(later)
	check(pause.options.apply() == "", "Apply in a game")
	check(session.autosave_every == 0, "autosave off now")
	_check_picture(m.world, later)
	check(m.get_viewport().msaa_3d == Viewport.MSAA_2X, "high quality smooths edges (MSAA 2x)")
	pause.options.back()
	pause.close()
	check(not m.get_tree().paused, "playing again")


## The world's view distance, detail and shadows follow the options (only
## with a renderer: a headless world keeps its defaults).
func _check_picture(w: World, o: GameOptions) -> void:
	if is_headless():
		check(w.view_distance == GameOptions.BASE_VIEW_DISTANCE, "headless: the terrain distance is left alone")
		return
	check(w.terrain.view_distance == o.terrain_distance(), "terrain drawn to %d m" % w.terrain.view_distance)
	check(is_equal_approx(w.terrain.lod_distance, o.lod_distance()), "terrain detail %.0f m" % w.terrain.lod_distance)
	check(w.sky.light.shadow_enabled == o.shadows(), "shadows %s" % ("on" if o.shadows() else "off"))
	check(is_equal_approx(w.flora_layer.range_scale(), o.view_distance), "plants drawn to %d %%" % roundi(w.flora_layer.range_scale() * 100.0))
	check(is_equal_approx(w.flora_layer.tree_distance(), o.tree_range()), "trees drawn to %.0f m" % w.flora_layer.tree_distance())
	check(is_equal_approx(w.flora_layer.leaf_distance(), o.leaf_distance), "trees have leaves to %.0f m" % w.flora_layer.leaf_distance())


func _key(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)

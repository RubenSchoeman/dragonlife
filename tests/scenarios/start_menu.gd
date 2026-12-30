extends Scenario
## Phase 12 task 1: the start menu. A new game through the real controls
## (a water adult, creative, hard, seed "dragons"), the world and dragon are
## as chosen and saved with their player and start stage; the save is listed,
## loads as the same player and dragon (also from the command line without
## --dragon), a delete asks first and removes it.
## Real renderer: `tools/screenshot.sh start_menu` (main, new_game, load).
const TAGS := ["smoke", "visual"]

const MENU := true
const WORLD := "Scenario Menu"


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	SaveCatalog.delete(WORLD)
	var menu := main().start_menu
	check(menu != null, "the game starts at the start menu")
	check(main().session == null, "no game is running yet")
	if menu == null:
		return
	check(menu.page() == "Main", "on the main page")
	await wait_frames(2)
	await screenshot("main")

	menu.open_new_game()
	check(menu.page() == "NewGame", "New game opens its page")
	var setup := GameSetup.new()
	setup.world_name = WORLD
	setup.seed_text = "dragons"
	setup.player_name = ""
	setup.dragon_type = &"water"
	setup.start_stage = &"adult"
	setup.creative = true
	setup.difficulty = "hard"
	menu.fill(setup)
	var start_button := menu.find_child("StartButton", true, false) as Button
	start_button.pressed.emit()
	await wait_frames(1)
	var problem := menu.find_child("Problem", true, false) as Label
	check(problem.text.contains("name"), "without a name it says so: %s" % problem.text)
	check(main().session == null, "and does not start")
	setup.player_name = "Ann"
	menu.fill(setup)
	await wait_frames(2)
	await screenshot("new_game")
	start_button.pressed.emit()
	await wait_frames(3)

	var session := main().session
	check(session != null and main().dragon != null, "Start starts the game")
	if session == null or main().dragon == null:
		return
	check(main().start_menu == null, "the menu is gone")
	var d := main().dragon
	check(d.species.id == &"water", "a water dragon: %s" % d.species.id)
	check(d.stage.id == &"adult", "an adult: %s" % d.stage.id)
	check(d.player_name == "Ann", "named Ann")
	check(session.settings.creative, "creative mode")
	check(session.settings.preset_name() == "hard", "hard: %s" % session.settings.preset_name())
	check(world().world_seed == GameSetup.seed_from_text("dragons", 0), "the seed made from the text: %d" % world().world_seed)
	check(session.config.save_name == WORLD, "saved as %s: %s" % [WORLD, session.config.save_name])
	await wait_physics_frames(10)
	session.save_world()

	var s := SaveCatalog.summary(WorldSave.SAVES_DIR.path_join(WORLD))
	check(s["error"] == "", "the save reads: %s" % s["error"])
	check(s["player"] == "Ann" and s["dragon"] == "water", "the save knows its player and dragon: %s %s" % [s["player"], s["dragon"]])
	check(s["start_stage"] == "adult", "and what lives start as: %s" % s["start_stage"])
	var saved := WorldSave.read(WorldSave.SAVES_DIR.path_join(WORLD))
	var ws := WorldSettings.new()
	ws.from_dict((saved["save"] as WorldSave).settings if saved.has("save") else {})
	check(ws.creative and ws.preset_name() == "hard", "the world's mode and difficulty are saved")

	# The command line without --dragon or --start: the save decides.
	var cfg := NetConfig.from_args({"save": WORLD, "name": "Ann"})
	check(cfg.dragon_type == &"fire" and cfg.start_stage == &"egg", "the command line's defaults before loading")
	var probe := Session.new(cfg)
	check(probe._open_save() == OK, "the save opens")
	check(cfg.dragon_type == &"water", "the saved player's dragon is used: %s" % cfg.dragon_type)
	check(cfg.start_stage == &"adult", "the saved start stage is used: %s" % cfg.start_stage)
	probe.free()
	var typed := NetConfig.from_args({"save": WORLD, "name": "Ann", "dragon": "fire", "start": "egg"})
	probe = Session.new(typed)
	probe._open_save()
	check(typed.dragon_type == &"fire" and typed.start_stage == &"egg", "what was typed wins")
	probe.free()

	# A second menu (going back to it is task 2) lists, loads and deletes.
	var other := StartMenu.new()
	other.name = "OtherMenu"
	main().add_child(other)
	await wait_frames(1)
	other.show_page("Main")
	check(not (other.find_child("LoadButton", true, false) as Button).disabled, "Load game can be pressed")
	other.open_load()
	check(other.listed_saves().has(WORLD), "the save is listed: %s" % ", ".join(other.listed_saves()))
	if not other.listed_saves().is_empty():
		check(other.listed_saves()[0] == WORLD, "newest first")
	await wait_frames(2)
	await screenshot("load")
	var asked: Array[NetConfig] = []
	other.start_requested.connect(func(c: NetConfig) -> void: asked.append(c))
	var row := _row(other, WORLD)
	(row.find_child("PlayButton", true, false) as Button).pressed.emit()
	check(asked.size() == 1, "Play asks for a game")
	if asked.size() == 1:
		var c := asked[0]
		check(c.save_name == WORLD and c.player_name == "Ann" and c.dragon_type == &"water" and c.start_stage == &"adult",
				"as the saved player and dragon: %s %s %s %s" % [c.save_name, c.player_name, c.dragon_type, c.start_stage])
		check(c.mode == NetConfig.Mode.SINGLEPLAYER, "in singleplayer")

	# This game would save itself again when it ends.
	session.world_save = null
	(row.find_child("DeleteButton", true, false) as Button).pressed.emit()
	check(other.page() == "Confirm", "Delete asks first")
	var question := other.find_child("Question", true, false) as Label
	check(question.text.contains(WORLD) and question.text.contains("cannot be undone"), "naming the save: %s" % question.text)
	(other.find_child("CancelButton", true, false) as Button).pressed.emit()
	check(other.page() == "Load" and other.listed_saves().has(WORLD), "Cancel keeps it")
	(_row(other, WORLD).find_child("DeleteButton", true, false) as Button).pressed.emit()
	(other.find_child("Confirm", true, false).find_child("DeleteButton", true, false) as Button).pressed.emit()
	await wait_frames(1)
	check(not other.listed_saves().has(WORLD), "Delete removes it from the list")
	check(not DirAccess.dir_exists_absolute(WorldSave.SAVES_DIR.path_join(WORLD)), "and its folder")
	other.queue_free()


func _row(menu: StartMenu, save_name: String) -> Control:
	for r in menu.find_child("Rows", true, false).get_children():
		if not r.is_queued_for_deletion() and r.get_meta("save") == save_name:
			return r
	return null

extends Scenario
## Phase 12 task 3: the pause menu and autosave. A new singleplayer game from
## the start menu; Esc opens the pause menu (the game pauses through the time
## menu's state) and closes it again; a game paused by the time menu stays
## paused; the upgrade screen and the console keep their Esc; Save writes the
## save and says so; an autosave shows the quiet "Saved" line; Quit game
## saves first; Main menu saves and goes back to the start menu. Then the
## save hosted from Load: the menu does not pause a shared game.
## Real renderer: `tools/screenshot.sh pause_menu` (open, hosted).
const TAGS := ["visual"]

const MENU := true
const WORLD := "Scenario Pause"
const PORT := 24581


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	SaveCatalog.delete(WORLD)
	var menu := main().start_menu
	check(menu != null, "the game starts at the start menu")
	if menu == null:
		return
	menu.open_new_game()
	var setup := GameSetup.new()
	setup.world_name = WORLD
	setup.seed_text = "7"
	setup.player_name = "Pia"
	setup.start_stage = &"adult"
	menu.fill(setup)
	(menu.find_child("StartButton", true, false) as Button).pressed.emit()
	await wait_frames(3)
	var m := main()
	var session := m.session
	check(session != null and m.dragon != null, "the game starts")
	if session == null or m.dragon == null:
		return
	check(await wait_for_landing(60.0), "the dragon lands")
	var pause := m.pause_menu
	check(pause != null and not pause.is_open(), "there is a pause menu, closed")

	# Esc opens it; singleplayer pauses.
	_key("ui_cancel")
	await wait_frames(3)
	check(pause.is_open(), "Esc opens the pause menu")
	check(m.get_tree().paused and session.time_control.paused, "singleplayer is paused while it is open")
	check(session.time_control.label() == "Paused", "the time menu shows it: %s" % session.time_control.label())
	check(not m.controller.enabled, "the dragon is not steered")
	for b in ["ResumeButton", "OptionsButton", "SaveButton", "MainMenuButton", "QuitButton"]:
		check(pause.find_child(b, true, false) != null, "it has %s" % b)
	check(not (pause.find_child("OptionsButton", true, false) as Button).disabled, "Options can be pressed (scenario options)")
	check(not (pause.find_child("SaveButton", true, false) as Button).disabled, "Save can be pressed")
	var status := pause.find_child("Status", true, false) as Label
	note("status_on_open", status.text)
	# Keys meant for the game do nothing while it is open.
	_key("upgrades")
	await wait_frames(3)
	check(not m.upgrade_screen.is_open(), "the upgrade key does nothing under the pause menu")
	await screenshot("open")

	# Esc again: closed, playing again.
	_key("ui_cancel")
	await wait_frames(3)
	check(not pause.is_open(), "Esc closes it")
	check(not m.get_tree().paused and not session.time_control.paused, "and the game plays again")
	check(m.controller.enabled, "the dragon is steered again")
	# Resume does the same.
	pause.open()
	(pause.find_child("ResumeButton", true, false) as Button).pressed.emit()
	check(not pause.is_open() and not m.get_tree().paused, "Resume closes it and plays")

	# Paused by the time menu: still paused after the pause menu.
	session.time_control.pause()
	session.apply_time_control()
	pause.open()
	pause.close()
	check(m.get_tree().paused, "a game paused by the time menu stays paused")
	session.time_control.play(1.0)
	session.apply_time_control()

	# The upgrade screen and the console keep their Esc.
	m.upgrade_screen.open()
	_key("ui_cancel")
	await wait_frames(3)
	check(not m.upgrade_screen.is_open() and not pause.is_open(), "Esc closes the upgrade screen, not opening the pause menu")
	m.console.set_open(true)
	_key("ui_cancel")
	await wait_frames(3)
	check(not m.console.is_open() and not pause.is_open(), "Esc closes the console, not opening the pause menu")

	# Save.
	var saves: Array = []
	session.saved.connect(func(msg: String, auto: bool) -> void: saves.append([msg, auto]))
	pause.open()
	(pause.find_child("SaveButton", true, false) as Button).pressed.emit()
	check(saves.size() == 1 and not saves[0][1], "Save saves (not as an autosave)")
	check(status.text == "Saved just now", "and says so: %s" % status.text)
	check(session.last_saved_msec >= 0, "the time of the save is kept")
	check(SaveCatalog.summary(WorldSave.SAVES_DIR.path_join(WORLD))["error"] == "", "the save reads")
	pause.close()

	# Autosave: a quiet "Saved" line.
	session.autosave_every = 20
	var t0 := Time.get_ticks_msec()
	while saves.size() < 2 and Time.get_ticks_msec() - t0 < 3000:
		await wait_frames(1)
	check(saves.size() >= 2 and saves[1][1], "an autosave comes at the interval")
	check(Hud.saved_alpha(session.last_saved_msec, Time.get_ticks_msec()) > 0.0, "the HUD shows Saved for a moment")
	session.autosave_every = 0
	var count := saves.size()
	await wait_physics_frames(45)
	check(saves.size() == count, "autosave off: no more saves")
	session.autosave_every = Session.AUTOSAVE_EVERY

	# Quit game saves first (the quitting itself is replaced here).
	var quits := [0]
	pause.quit_action = func() -> void: quits[0] += 1
	pause.open()
	saves.clear()
	(pause.find_child("QuitButton", true, false) as Button).pressed.emit()
	check(quits[0] == 1, "Quit game quits")
	check(saves.size() == 1, "after saving")
	pause.close()

	# Main menu: saves and goes back to the start menu.
	await wait_physics_frames(5)
	var where := m.dragon.global_position
	saves.clear()
	pause.open()
	var old := m.get_instance_id()
	(pause.find_child("MainMenuButton", true, false) as Button).pressed.emit()
	check(saves.size() == 1, "Main menu saves first (once: %d)" % saves.size())
	menu = await _menu_after(old, 10.0)
	check(menu != null, "and the start menu comes back")
	if menu == null:
		return
	check(not menu.get_tree().paused, "not paused at the menu")
	menu.open_load()
	check(menu.listed_saves().has(WORLD), "the world is listed")

	# Hosted: the pause menu does not pause a shared game.
	menu.set_load_host(true, str(PORT))
	(_row(menu, WORLD).find_child("PlayButton", true, false) as Button).pressed.emit()
	await wait_frames(3)
	m = main()
	session = m.session
	check(session != null and m.dragon != null and session.config.mode == NetConfig.Mode.HOST, "the save is hosted")
	if session == null or m.dragon == null:
		return
	check(m.dragon.global_position.distance_to(where) < 3.0, "the dragon is where it was left (%.1f m)" % m.dragon.global_position.distance_to(where))
	pause = m.pause_menu
	pause.open()
	var tick := session.tick
	await wait_physics_frames(10)
	check(not m.get_tree().paused and session.tick > tick, "a shared game runs on under the menu")
	check(not (pause.find_child("SaveButton", true, false) as Button).disabled, "the host may save")
	check(pause.status_text().contains("Not saved") or pause.status_text().contains("Saved"), "the status says when it saved: %s" % pause.status_text())
	await screenshot("hosted")
	old = m.get_instance_id()
	(pause.find_child("MainMenuButton", true, false) as Button).pressed.emit()
	menu = await _menu_after(old, 10.0)
	check(menu != null, "the host goes back to the start menu")
	check(multiplayer.multiplayer_peer is OfflineMultiplayerPeer, "the network peer is closed")
	SaveCatalog.delete(WORLD)


func _key(action: String) -> void:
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
	return null

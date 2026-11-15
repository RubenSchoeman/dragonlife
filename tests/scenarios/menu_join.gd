extends Scenario
## Phase 12 task 2: hosting and joining from the start menu, and coming back
## to it. A real dedicated server is started as a second process (its
## standard input is a pipe, so it can be told to `quit`). Through the menu's
## controls: a join with no address is refused by the page; a join to a port
## nobody listens on comes back to the menu with "Could not reach"; a join to
## the server plays as the chosen name and dragon; a refusal comes back with
## the reason; the server quitting brings the client back with "closed the
## connection". Then a new game hosted on a port, left, and its save hosted
## again from Load (the port was given back).

const MENU := true
const PORT := 24571
const WORLD := "Scenario Host"
const SERVER_SEED := 3

var _server := {}
var _server_log: FileAccess
var _server_out := ""


func timeout_seconds() -> float:
	return 240.0


func run() -> void:
	Session.connect_timeout = 3.0
	SaveCatalog.delete(WORLD)
	_start_server()
	check(not _server.is_empty(), "the dedicated server process started")
	var menu := main().start_menu
	check(menu != null, "the game starts at the start menu")
	if menu == null or _server.is_empty():
		return
	check(menu.find_child("JoinButton", true, false) != null, "the main page has Join a game")

	# The page itself refuses an empty address.
	(menu.find_child("JoinButton", true, false) as Button).pressed.emit()
	check(menu.page() == "Join", "Join a game opens its page")
	var j := JoinSetup.new()
	j.player_name = "Cleo"
	j.dragon_type = &"ice"
	menu.fill_join(j)
	_press(menu, "Join", "JoinGameButton")
	var problem := menu.find_child("Join", true, false).find_child("Problem", true, false) as Label
	check(problem.text.contains("address"), "without an address it says so: %s" % problem.text)
	check(main().session == null, "and does not join")

	# Nobody listens on this port.
	j.address_text = "127.0.0.1:%d" % (PORT + 1)
	menu.fill_join(j)
	var old := main().get_instance_id()
	_press(menu, "Join", "JoinGameButton")
	await wait_frames(1)
	check(main().session != null and main().session.config.mode == NetConfig.Mode.CLIENT, "Join starts a client")
	check(menu.page() == "Connecting", "the menu says it is joining: %s" % menu.page())
	var status := menu.find_child("Status", true, false) as Label
	check(status.text.contains("127.0.0.1:%d" % (PORT + 1)), "naming the address: %s" % status.text)
	await screenshot("connecting")
	menu = await _menu_after(old, 15.0)
	check(menu != null, "an unreachable server brings back the start menu")
	if menu == null:
		return
	check(menu.message.contains("Could not reach"), "saying why: %s" % menu.message)
	check(menu.page() == "Main" and _message_shown(menu), "on the main page")
	await screenshot("unreachable")

	# The real server.
	check(await _wait_server_ready(30.0), "the dedicated server is listening")
	if not await _join(menu, j, PORT):
		return
	var d := main().dragon
	check(main().session.config.mode == NetConfig.Mode.CLIENT, "playing as a client")
	check(main().start_menu == null, "the menu is gone")
	check(d.species.id == &"ice" and d.player_name == "Cleo", "as the chosen dragon and name: %s %s" % [d.species.id, d.player_name])
	check(world().world_seed == SERVER_SEED, "in the server's world: seed %d" % world().world_seed)

	# A refusal (the server's answer to another game version), then back.
	old = main().get_instance_id()
	main().session.refused("Different game version (server 1, you 2)")
	menu = await _menu_after(old, 10.0)
	check(menu != null and menu.message.contains("refused") and menu.message.contains("version"),
			"a refusal brings back the menu with the reason: %s" % (menu.message if menu != null else "no menu"))
	if menu == null:
		return

	# Join again, then the server goes away.
	if not await _join(menu, j, PORT):
		return
	check(main().dragon.player_name == "Cleo", "joined again")
	await wait_seconds(1.0)
	old = main().get_instance_id()
	(_server["stdio"] as FileAccess).store_string("quit\n")
	(_server["stdio"] as FileAccess).flush()
	menu = await _menu_after(old, 40.0)
	check(menu != null, "the server quitting brings back the start menu")
	if menu == null:
		return
	check(menu.message.contains("closed the connection"), "saying why: %s" % menu.message)
	await screenshot("server_gone")
	# The exit code (not is_process_running, which counts a child nobody has
	# waited for) says whether it ended.
	var t0 := Time.get_ticks_msec()
	var code := OS.get_process_exit_code(_server["pid"])
	while code == -1 and Time.get_ticks_msec() - t0 < 15000:
		await wait_frames(5)
		code = OS.get_process_exit_code(_server["pid"])
	check(code == 0, "the server process ended cleanly: exit code %d" % code)

	# Host a new game.
	menu.open_new_game()
	var g := GameSetup.new()
	g.world_name = WORLD
	g.seed_text = "7"
	g.player_name = "Hal"
	g.start_stage = &"adult"
	g.host = true
	g.port_text = "99999"
	menu.fill(g)
	_press(menu, "NewGame", "StartButton")
	await wait_frames(1)
	problem = menu.find_child("NewGame", true, false).find_child("Problem", true, false) as Label
	check(problem.text.contains("port"), "a bad port is refused by the page: %s" % problem.text)
	g.port_text = str(PORT + 2)
	menu.fill(g)
	await screenshot("host")
	_press(menu, "NewGame", "StartButton")
	await wait_frames(3)
	var session := main().session
	check(session != null and main().dragon != null, "Start hosts the game")
	if session == null or main().dragon == null:
		return
	check(session.config.mode == NetConfig.Mode.HOST and session.config.port == PORT + 2,
			"as host on port %d: %s %d" % [PORT + 2, session.config.mode_name(), session.config.port])
	check(multiplayer.multiplayer_peer is ENetMultiplayerPeer, "with a network peer others can join")
	check(session.config.save_name == WORLD, "saved as %s" % WORLD)
	await wait_physics_frames(10)

	# Leaving saves and gives the port back; Load hosts the save again.
	old = main().get_instance_id()
	main().leave_game("")
	menu = await _menu_after(old, 10.0)
	check(menu != null and menu.message.is_empty() and not _message_shown(menu), "leaving shows the menu without a message")
	if menu == null:
		return
	check(multiplayer.multiplayer_peer is OfflineMultiplayerPeer, "the network peer is closed")
	menu.open_load()
	check(menu.listed_saves().has(WORLD), "the hosted world was saved: %s" % ", ".join(menu.listed_saves()))
	menu.set_load_host(true, str(PORT + 2))
	var row := _row(menu, WORLD)
	if row == null:
		return
	(row.find_child("PlayButton", true, false) as Button).pressed.emit()
	await wait_frames(3)
	session = main().session
	check(session != null and main().dragon != null and session.config.mode == NetConfig.Mode.HOST,
			"Load hosts the save again on the same port")
	if session != null and main().dragon != null:
		check(main().dragon.player_name == "Hal", "as its player: %s" % main().dragon.player_name)
	old = main().get_instance_id()
	main().leave_game("")
	menu = await _menu_after(old, 10.0)
	SaveCatalog.delete(WORLD)
	Session.connect_timeout = 10.0


## Joins through the Join page; true once the server has welcomed us.
func _join(menu: StartMenu, j: JoinSetup, port: int) -> bool:
	menu.open_join()
	j.address_text = "127.0.0.1:%d" % port
	menu.fill_join(j)
	_press(menu, "Join", "JoinGameButton")
	var t0 := Time.get_ticks_msec()
	while main() != null and main().dragon == null and Time.get_ticks_msec() - t0 < 30000:
		if main().start_menu != null and main().start_menu.page() == "Main":
			break  # sent back to the menu
		await wait_frames(5)
	var ok := main() != null and main().dragon != null
	check(ok, "joined the server on port %d%s" % [port, "" if ok or main() == null or main().start_menu == null else ": " + main().start_menu.message])
	return ok


## Waits for the main scene to be reloaded with the start menu showing.
func _menu_after(old_id: int, seconds: float) -> StartMenu:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		await wait_frames(2)
		var m := main()
		if m != null and m.get_instance_id() != old_id and m.start_menu != null and m.start_menu.is_node_ready():
			return m.start_menu
	return null


func _press(menu: StartMenu, page_name: String, button: String) -> void:
	(menu.find_child(page_name, true, false).find_child(button, true, false) as Button).pressed.emit()


func _message_shown(menu: StartMenu) -> bool:
	var l := menu.find_child("Message", true, false) as Label
	return l != null and l.visible and not l.text.is_empty()


func _row(menu: StartMenu, save_name: String) -> Control:
	for r in menu.find_child("Rows", true, false).get_children():
		if not r.is_queued_for_deletion() and r.get_meta("save") == save_name:
			return r
	check(false, "no row for %s" % save_name)
	return null


# --- The dedicated server process --------------------------------------------

func _start_server() -> void:
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--",
			"--server=%d" % PORT, "--seed=%d" % SERVER_SEED, "--nosave"])
	_server = OS.execute_with_pipe(OS.get_executable_path(), args, false)
	_server_log = FileAccess.open(out_dir.path_join("menu_join_server.log"), FileAccess.WRITE)


func _wait_server_ready(seconds: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		if _server_out.contains("dedicated on port %d" % PORT):
			return true
		await wait_frames(5)
	return false


## Keeps the server's output flowing (a full pipe would stop it) into a log.
func _process(_delta: float) -> void:
	if _server.is_empty():
		return
	for key in ["stdio", "stderr"]:
		var f: FileAccess = _server[key]
		var bytes := f.get_buffer(65536)
		if bytes.is_empty():
			continue
		var text := bytes.get_string_from_utf8()
		_server_out += text
		if _server_log != null:
			_server_log.store_string(text)
			_server_log.flush()


func _exit_tree() -> void:
	if not _server.is_empty() and OS.is_process_running(_server["pid"]):
		OS.kill(_server["pid"])

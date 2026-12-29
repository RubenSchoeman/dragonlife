class_name Main
extends Node3D
## Entry scene. Shows the start menu, or with game arguments on the command
## line starts at once. A game is a Session (singleplayer, host, client or
## dedicated server; see NetConfig) which creates the world and
## the dragons; Main attaches the camera and keyboard control to the local
## player's dragon. `-- --seed=<n>` picks the world seed (server side).
## F3 (or the `freecam` command) switches to a free-flying debug camera.

## View distance (m) of the collision-only terrain viewer on the player's
## body: past the finest detail level (lod_distance, where collision is).
const BODY_VIEW_DISTANCE := 160

var config: NetConfig
var session: Session
## Null on a client until the server has welcomed it.
var world: World
## The local player's body; null on a dedicated server.
var body: PlayerBody
## The local player's dragon; null on a dedicated server or for a human.
var dragon: Dragon
var dragon_camera: DragonCamera
var free_camera: FreeFlyCamera
var controller: PlayerController
## The local dragon's night vision (G); null for a human.
var night_vision: NightVision
var hud: Hud
var time_menu: TimeMenu
var upgrade_screen: UpgradeScreen
var pause_menu: PauseMenu
var console: ConsoleOverlay
## The world's background sound (machines with a screen and a player).
var ambience: Ambience
## The score (machines with a screen and a player).
var music: Music
## Shown before a game starts (null while playing).
var start_menu: StartMenu
var _controller_was_enabled := true
var _controller_before_pause := true
## Terrain loads around this node; it follows whatever the player controls.
var focus: Node3D
## Keeps colliding terrain round the player's body while the free camera
## (and with it `focus`) is far off: without it the ground under the body
## unloads and it falls through.
var body_focus: Node3D

## Set by `leave_game`: the reloaded scene shows the start menu with this
## message instead of reading the command line again.
static var _back_to_menu := false
static var _menu_message := ""
## The options file is read and applied once per run (not again on going
## back to the menu, which would undo a window the player resized).
static var _options_applied := false


func _ready() -> void:
	# Only dragons are interpolated between physics ticks (they turn it on).
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	InputDefaults.apply()
	_apply_options_once()
	if _back_to_menu:
		_back_to_menu = false
		show_start_menu(_menu_message)
		return
	var args := Cmdline.user_args()
	if wants_menu(args):
		show_start_menu()
		return
	var c := NetConfig.from_args(args)
	if args.has("scenario") and not args.has("dragon"):
		var scenario_type := Scenario.dragon_type_of(Scenario.path_of(args["scenario"]))
		if scenario_type != &"":
			c.dragon_type = scenario_type
			c.given.append("dragon")
	if args.has("scenario") and Scenario.test_level_of(Scenario.path_of(args["scenario"])):
		c.world_seed = TestLevelShape.SEED
	if args.has("scenario") and Scenario.cave_level_of(Scenario.path_of(args["scenario"])) > 0:
		c.world_seed = CaveLevelShape.seed_of(Scenario.cave_level_of(Scenario.path_of(args["scenario"])))
	if args.has("scenario") and not args.has("body"):
		c.body_kind = Scenario.body_of(Scenario.path_of(args["scenario"]))
	if args.has("scenario") and not args.has("start"):
		c.start_stage = Scenario.start_stage_of(Scenario.path_of(args["scenario"]))
		c.given.append("start")
	if c.error.is_empty() and GrowthRules.by_id(c.start_stage) == null:
		c.error = "Unknown --start stage: %s (%s)" % [c.start_stage, ", ".join(LifeCommands.stage_ids())]
	if not c.error.is_empty():
		push_error(c.error)
		get_tree().quit(2)
		return
	if start_game(c) != OK and not args.has("scenario"):
		get_tree().quit(1)


## Reads `user://options.cfg` and applies it, before the menu. Scenarios
## keep the defaults (the owner's options must not change a test) unless
## they set their own.
func _apply_options_once() -> void:
	if _options_applied:
		return
	_options_applied = true
	if not Cmdline.user_args().has("scenario"):
		GameOptions.set_active(GameOptions.read())
	GameOptions.active().apply_engine(get_viewport())


## The start menu comes first when no game argument was given, or when a
## scenario declares `const MENU := true`.
static func wants_menu(args: Dictionary) -> bool:
	if args.has("scenario"):
		return Scenario.wants_menu_of(Scenario.path_of(args["scenario"]))
	return NetConfig.wants_menu(args)


func show_start_menu(message: String = "") -> void:
	start_menu = StartMenu.new()
	start_menu.name = "StartMenu"
	start_menu.message = message
	start_menu.start_requested.connect(_on_start_requested)
	start_menu.cancel_requested.connect(func() -> void: leave_game(""))
	add_child(start_menu)


func _on_start_requested(c: NetConfig) -> void:
	if c.mode == NetConfig.Mode.CLIENT:
		# The menu stays up (Connecting, with Cancel) until the server welcomes us.
		start_menu.show_connecting(c)
	else:
		start_menu.queue_free()
		start_menu = null
	if start_game(c) != OK:
		# Nothing of the failed game is kept; the menu says why.
		var why := "Could not start %s" % (c.save_name if not c.save_name.is_empty() else "the game")
		if session != null and not session.start_error.is_empty():
			why = session.start_error
		leave_game(why)


## Ends the game (a server saves on the way out) and shows the start menu,
## with `reason` on its main page. The main scene is reloaded, so nothing of
## the game is left behind.
func leave_game(reason: String) -> void:
	if not reason.is_empty():
		print("[menu] back to the start menu: ", reason)
	_back_to_menu = true
	_menu_message = reason
	get_tree().paused = false
	get_tree().reload_current_scene.call_deferred()


## Starts a game: singleplayer, host, client or dedicated server.
func start_game(c: NetConfig) -> Error:
	config = c
	if World.has_visuals():
		SoundBank.warm(Ambience.sound_ids() + Music.sound_ids())
	session = Session.new(config)
	session.name = "Session"
	session.dragon_parent = self
	session.world_ready.connect(_on_world_ready)
	session.local_body_ready.connect(_on_local_body_ready)
	session.ended.connect(_on_session_ended)
	session.autosave_every = GameOptions.active().autosave_ticks()
	add_child(session)
	NetCommands.register(session)
	EditCommands.register(session)
	VitalsCommands.register(session)
	SettingsCommands.register(session)
	FaunaCommands.register(session)
	HumanCommands.register(session)
	RaidCommands.register(session)
	AbilityCommands.register(session)
	FireCommands.register(session)
	StormCommands.register(session)
	PatchCommands.register(session)
	LifeCommands.register(session)
	NpcCommands.register(session)
	WildCommands.register(session)
	CourtshipCommands.register(session)
	PartCommands.register(session)
	LevelCommands.register(session)
	TargetCommands.register(session)
	SoundCommands.register(self)
	PerfCommands.register()
	BalanceCommands.register()
	return session.start()


func _on_world_ready(p_world: World) -> void:
	world = p_world
	if config.has_local_player():
		WorldCommands.register(world, subject, teleport_subject)
		CastleCommands.register(world, subject, teleport_subject, session)
		FarmCommands.register(world, subject, teleport_subject, session)
		EconomyCommands.register(world, subject, session)
		RoadCommands.register(world, subject, teleport_subject, session)


## The local player's body is ready: camera, controls, HUD and menus for
## a dragon or a human (docs/design/human_player.md, "Part B").
func _on_local_body_ready(p_body: PlayerBody) -> void:
	body = p_body
	dragon = p_body as Dragon
	if World.has_visuals():
		if dragon != null:
			dragon.ensure_sounds().hear_health = true
		ensure_ambience()
		ensure_music()
	if start_menu != null:
		start_menu.queue_free()
		start_menu = null
	focus = Node3D.new()
	focus.name = "Focus"
	add_child(focus)
	focus.position = body.global_position
	world.add_viewer(focus)
	if body_focus != null:
		body_focus.queue_free()
	body_focus = Node3D.new()
	body_focus.name = "BodyFocus"
	add_child(body_focus)
	body_focus.position = body.global_position
	world.add_viewer(body_focus, true, BODY_VIEW_DISTANCE, false)

	dragon_camera = DragonCamera.new(body)
	dragon_camera.name = "DragonCamera"
	if body.body_kind() == PlayerBody.KIND_HUMAN:
		dragon_camera.fit_human()
	add_child(dragon_camera)
	dragon_camera.look_from_behind(body.heading())
	dragon_camera.current = true

	free_camera = FreeFlyCamera.new()
	free_camera.name = "FreeFlyCamera"
	add_child(free_camera)

	controller = PlayerController.new(body, dragon_camera)
	controller.name = "PlayerController"
	add_child(controller)
	if night_vision != null:
		night_vision.queue_free()
		night_vision = null
	if dragon != null:
		night_vision = NightVision.new(dragon, world)
		night_vision.name = "NightVision"
		add_child(night_vision)
		dragon.night_vision = night_vision
	DragonCommands.register(self)
	MoveLog.register(self)
	if dragon != null and Cmdline.user_args().has("movelog") and get_node_or_null("MoveLog") == null:
		MoveLog.start(self, dragon, dragon_camera)

	hud = Hud.new(session)
	hud.name = "Hud"
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(hud)
	time_menu = TimeMenu.new(session)
	time_menu.name = "TimeMenu"
	add_child(time_menu)
	upgrade_screen = UpgradeScreen.new(session)
	upgrade_screen.name = "UpgradeScreen"
	add_child(upgrade_screen)
	# After the upgrade screen: it hears keys first while open.
	pause_menu = PauseMenu.new(session)
	pause_menu.name = "PauseMenu"
	pause_menu.leave_action = func() -> void: leave_game("")
	pause_menu.toggled.connect(_on_pause_toggled)
	add_child(pause_menu)
	pause_menu.options.applied.connect(use_options)
	console = ConsoleOverlay.new()
	console.name = "Console"
	console.process_mode = Node.PROCESS_MODE_ALWAYS
	console.toggled.connect(_on_console_toggled)
	add_child(console)


## Options applied in a game: the world's picture and the autosave.
func use_options(o: GameOptions) -> void:
	if world != null:
		world.use_options(o)
	if session != null:
		session.autosave_every = o.autosave_ticks()


func _on_session_ended(reason: String) -> void:
	print("[net] ", reason)
	# A scenario started from the command line (the multiplayer test) decides
	# for itself; everyone else goes back to the start menu.
	var args := Cmdline.user_args()
	if args.has("scenario") and not wants_menu(args):
		return
	leave_game(reason)


func _process(_delta: float) -> void:
	if focus != null:
		focus.global_position = subject().global_position
	if body_focus != null and body != null and is_instance_valid(body):
		body_focus.global_position = body.global_position


func _unhandled_input(event: InputEvent) -> void:
	if body == null or console == null or console.is_open():
		return
	# The upgrade screen keeps the mouse free while it is open.
	if upgrade_screen != null and upgrade_screen.is_open():
		return
	if pause_menu != null and pause_menu.is_open():
		return
	if event.is_action_pressed("ui_cancel"):
		pause_menu.open()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("toggle_freecam"):
		set_freecam(not is_freecam())


## While the console is open the keyboard types there, not into the game.
func _on_console_toggled(open: bool) -> void:
	if open:
		_controller_was_enabled = controller.enabled
		controller.enabled = false
	else:
		controller.enabled = _controller_was_enabled
	free_camera.set_process(not open)


## While the pause menu is open the dragon (or free camera) is not steered.
func _on_pause_toggled(open: bool) -> void:
	if open:
		_controller_before_pause = controller.enabled
		controller.enabled = false
	else:
		controller.enabled = _controller_before_pause
	free_camera.set_process(not open)


func is_freecam() -> bool:
	return free_camera != null and free_camera.current


## Switches between playing the dragon and the free-flying debug camera.
func set_freecam(on: bool) -> void:
	if on == is_freecam() or body == null:
		return
	if on:
		free_camera.global_transform = dragon_camera.global_transform
		free_camera.sync_look()
	free_camera.current = on
	dragon_camera.current = not on
	controller.enabled = not on


## The ambience, made now if there is none (headless scenarios call this).
func ensure_ambience() -> Ambience:
	if ambience == null and world != null:
		ambience = Ambience.new(world)
		ambience.name = "Ambience"
		add_child(ambience)
	return ambience


## The music, made now if there is none (headless scenarios call this);
## it follows the local dragon (a new life is a new dragon).
func ensure_music() -> Music:
	if music == null and world != null:
		music = Music.new(world, dragon, session.cues if session != null else null)
		music.name = "Music"
		add_child(music)
	if music != null:
		music.dragon = dragon
	return music


## What the player currently controls: its body, or the free camera.
func subject() -> Node3D:
	return free_camera if is_freecam() else body


func teleport_subject(pos: Vector3) -> void:
	if is_freecam():
		free_camera.global_position = pos
	else:
		if body is HumanBody and session.is_server():
			# A human cannot fly: `tp` puts it on the ground (in water, on
			# the bottom; it swims up), not 30 m up.
			pos = session.combat.ground_below(pos) + Vector3.UP * 0.3
		# The server decides where bodies are; on a client this asks it.
		session.teleport_local(pos)
	focus.global_position = pos

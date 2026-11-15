class_name Main
extends Node3D
## Entry scene. Starts a Session (singleplayer, host, client or dedicated
## server, from the command line; see NetConfig) which creates the world and
## the dragons; Main attaches the camera and keyboard control to the local
## player's dragon. `-- --seed=<n>` picks the world seed (server side).
## F3 (or the `freecam` command) switches to a free-flying debug camera.

var config: NetConfig
var session: Session
## Null on a client until the server has welcomed it.
var world: World
## The local player's dragon; null on a dedicated server.
var dragon: Dragon
var dragon_camera: DragonCamera
var free_camera: FreeFlyCamera
var controller: PlayerController
var hud: Hud
var time_menu: TimeMenu
var upgrade_screen: UpgradeScreen
var console: ConsoleOverlay
var _controller_was_enabled := true
## Terrain loads around this node; it follows whatever the player controls.
var focus: Node3D


func _ready() -> void:
	# Only dragons are interpolated between physics ticks (they turn it on).
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	InputDefaults.apply()
	var args := Cmdline.user_args()
	config = NetConfig.from_args(args)
	if args.has("scenario") and not args.has("dragon"):
		var scenario_type := Scenario.dragon_type_of(Scenario.path_of(args["scenario"]))
		if scenario_type != &"":
			config.dragon_type = scenario_type
	if args.has("scenario") and not args.has("start"):
		config.start_stage = Scenario.start_stage_of(Scenario.path_of(args["scenario"]))
	if config.error.is_empty() and GrowthRules.by_id(config.start_stage) == null:
		config.error = "Unknown --start stage: %s (%s)" % [config.start_stage, ", ".join(LifeCommands.stage_ids())]
	if not config.error.is_empty():
		push_error(config.error)
		get_tree().quit(2)
		return
	session = Session.new(config)
	session.name = "Session"
	session.dragon_parent = self
	session.world_ready.connect(_on_world_ready)
	session.local_dragon_ready.connect(_on_local_dragon_ready)
	session.ended.connect(_on_session_ended)
	add_child(session)
	NetCommands.register(session)
	EditCommands.register(session)
	VitalsCommands.register(session)
	SettingsCommands.register(session)
	FaunaCommands.register(session)
	AbilityCommands.register(session)
	LifeCommands.register(session)
	NpcCommands.register(session)
	WildCommands.register(session)
	CourtshipCommands.register(session)
	PartCommands.register(session)
	LevelCommands.register(session)
	if session.start() != OK and not Cmdline.user_args().has("scenario"):
		get_tree().quit(1)


func _on_world_ready(p_world: World) -> void:
	world = p_world
	if config.has_local_player():
		WorldCommands.register(world, subject, teleport_subject)


func _on_local_dragon_ready(p_dragon: Dragon) -> void:
	dragon = p_dragon
	focus = Node3D.new()
	focus.name = "Focus"
	add_child(focus)
	focus.position = dragon.global_position
	world.add_viewer(focus)

	dragon_camera = DragonCamera.new(dragon)
	dragon_camera.name = "DragonCamera"
	add_child(dragon_camera)
	dragon_camera.look_from_behind(dragon.motion.yaw)
	dragon_camera.current = true

	free_camera = FreeFlyCamera.new()
	free_camera.name = "FreeFlyCamera"
	add_child(free_camera)

	controller = PlayerController.new(dragon, dragon_camera)
	controller.name = "PlayerController"
	add_child(controller)
	DragonCommands.register(self)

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
	console = ConsoleOverlay.new()
	console.name = "Console"
	console.process_mode = Node.PROCESS_MODE_ALWAYS
	console.toggled.connect(_on_console_toggled)
	add_child(console)


func _on_session_ended(reason: String) -> void:
	print("[net] ", reason)
	# No menu to go back to yet; a scenario decides for itself.
	if not Cmdline.user_args().has("scenario"):
		get_tree().quit(1)


func _process(_delta: float) -> void:
	if focus != null:
		focus.global_position = subject().global_position


func _unhandled_input(event: InputEvent) -> void:
	if dragon == null or console.is_open():
		return
	# The upgrade screen keeps the mouse free while it is open.
	if upgrade_screen != null and upgrade_screen.is_open():
		return
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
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


func is_freecam() -> bool:
	return free_camera != null and free_camera.current


## Switches between playing the dragon and the free-flying debug camera.
func set_freecam(on: bool) -> void:
	if on == is_freecam() or dragon == null:
		return
	if on:
		free_camera.global_transform = dragon_camera.global_transform
		free_camera.sync_look()
	free_camera.current = on
	dragon_camera.current = not on
	controller.enabled = not on


## What the player currently controls: the dragon, or the free camera.
func subject() -> Node3D:
	return free_camera if is_freecam() else dragon


func teleport_subject(pos: Vector3) -> void:
	if is_freecam():
		free_camera.global_position = pos
	else:
		# The server decides where dragons are; on a client this asks it.
		session.teleport_local(pos)
	focus.global_position = pos

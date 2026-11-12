class_name Main
extends Node3D
## Entry scene: a generated world with the player's dragon in it.
## `-- --seed=<n>` picks the world seed. F3 (or the `freecam` command) switches
## to a free-flying debug camera and back.

var world: World
var dragon: Dragon
var dragon_camera: DragonCamera
var free_camera: FreeFlyCamera
var controller: PlayerController
## Terrain loads around this node; it follows whatever the player controls.
var focus: Node3D


func _ready() -> void:
	# Only the dragon is interpolated between physics ticks (it turns it on).
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	InputDefaults.apply()
	var args := Cmdline.user_args()
	world = World.new(int(args.get("seed", "1")))
	world.name = "World"
	add_child(world)

	var spawn := world.shape.find_land(Vector2.ZERO)
	var spawn_pos := Vector3(spawn.x, world.shape.height_at(spawn.x, spawn.y) + 1.0, spawn.y)

	focus = Node3D.new()
	focus.name = "Focus"
	add_child(focus)
	focus.position = spawn_pos
	world.add_viewer(focus)

	dragon = Dragon.new(DragonDef.load_by_id(StringName(args.get("dragon", "fire"))), world)
	dragon.name = "Dragon"
	add_child(dragon)
	dragon.teleport(spawn_pos, PI * 0.75)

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

	WorldCommands.register(world, subject, teleport_subject)
	DragonCommands.register(self)


func _process(_delta: float) -> void:
	focus.global_position = subject().global_position


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event.is_action_pressed("toggle_freecam"):
		set_freecam(not is_freecam())


func is_freecam() -> bool:
	return free_camera.current


## Switches between playing the dragon and the free-flying debug camera.
func set_freecam(on: bool) -> void:
	if on == is_freecam():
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
		dragon.teleport(pos)
	focus.global_position = pos

extends Node3D
## Entry scene. Until the dragon exists (Phase 2) this is a free-fly camera
## over a generated world. `-- --seed=<n>` picks the world seed.

var world: World
var camera: FreeFlyCamera


func _ready() -> void:
	InputDefaults.apply()
	var args := Cmdline.user_args()
	world = World.new(int(args.get("seed", "1")))
	world.name = "World"
	add_child(world)

	camera = FreeFlyCamera.new()
	camera.name = "FreeFlyCamera"
	add_child(camera)
	camera.current = true
	world.add_viewer(camera)
	var spawn := world.shape.find_land(Vector2.ZERO)
	camera.position = Vector3(spawn.x, world.shape.height_at(spawn.x, spawn.y) + 40.0, spawn.y)
	camera.aim_at(camera.position + Vector3(100.0, -25.0, 100.0))

	WorldCommands.register(world, camera)

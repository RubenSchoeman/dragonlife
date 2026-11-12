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

	# Temporary lighting; replaced by the sky rig.
	var env := WorldEnvironment.new()
	env.name = "TempEnvironment"
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.75, 0.95)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.55, 0.6)
	env.environment.fog_enabled = true
	env.environment.fog_light_color = Color(0.55, 0.75, 0.95)
	env.environment.fog_density = 0.0006
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.name = "TempSun"
	sun.rotation_degrees = Vector3(-40.0, 30.0, 0.0)
	add_child(sun)

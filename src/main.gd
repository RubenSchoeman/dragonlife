extends Node3D
## Entry scene. Phase 0 placeholder: a lit ground plane and a box so the
## run / scenario / screenshot pipeline has something to show.


func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.75, 0.95)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.65, 0.7)
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	add_child(sun)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40.0, 40.0)
	ground.mesh = plane
	ground.material_override = _flat(Color(0.35, 0.6, 0.3))
	add_child(ground)

	var box := MeshInstance3D.new()
	box.name = "PlaceholderBox"
	box.mesh = BoxMesh.new()
	box.position = Vector3(0.0, 0.5, 0.0)
	box.material_override = _flat(Color(0.8, 0.25, 0.2))
	add_child(box)

	var cam := Camera3D.new()
	cam.position = Vector3(3.0, 2.5, 5.0)
	add_child(cam)
	cam.look_at(Vector3(0.0, 0.5, 0.0))
	cam.current = true


func _flat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 1.0
	return m

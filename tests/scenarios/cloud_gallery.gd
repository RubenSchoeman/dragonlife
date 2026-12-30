extends Scenario
## Cumulus side by side (feature/clouds, docs/design/clouds.md): a row of
## clouds of a kind built from different seeds under a clear sky, to see how
## different they look. `tools/screenshot.sh cloud_gallery` → screenshots
## cloud_gallery_cumulus, _humilis, _congestus. Headless: the forms only.
const TAGS := ["visual", "world"]

const KINDS: Array[StringName] = [&"cumulus", &"cumulus_humilis", &"cumulus_congestus"]
const COUNT := 8
## The gallery's clouds are drawn at this size, so a row fits in view.
const SCALE := 0.3


func timeout_seconds() -> float:
	return 180.0


func run() -> void:
	var w := world()
	DebugConsole.execute("timescale 0")
	DebugConsole.execute("time 11")
	var cam := camera()
	for id in KINDS:
		var forms := {}
		for i in COUNT:
			forms[_spec(id, i).form] = true
		note(String(id) + "_forms", forms.keys())
		check(forms.size() >= 3, "%s: at least three forms among %d clouds" % [id, COUNT])
	if is_headless():
		return
	DebugConsole.execute("clouds cover 0")
	var mat := ShaderMaterial.new()
	mat.shader = CloudLayer.CLOUD_SHADER
	var start := cam.position
	for id in KINDS:
		var def := ContentRegistry.get_def("clouds", id) as CloudDef
		# Two rows of four in open sky, 1500 m up, the camera level with them.
		var gap := def.width.y * 1.15 * SCALE
		var row_h := def.tall.y * SCALE * 1.25
		var dist := gap * 4.0 * 0.75
		var sky_y := 1500.0
		var nodes: Array[Node3D] = []
		for i in COUNT:
			var s := _spec(id, i)
			var node := MeshInstance3D.new()
			node.mesh = CloudMeshes.build(s)
			node.material_override = mat
			node.scale = Vector3.ONE * SCALE
			var col := i % 4
			var row := i / 4
			node.position = Vector3(start.x + (col - 1.5) * gap, sky_y - row_h + row * row_h, start.z + dist)
			node.rotation.y = s.yaw
			w.add_child(node)
			nodes.append(node)
		cam.position = Vector3(start.x, sky_y + row_h * 0.1, start.z)
		cam.aim_at(Vector3(start.x, sky_y, start.z + dist))
		await wait_seconds(1.0)
		w.cloud_layer.copy_sky_params(mat)
		mat.set_shader_parameter(&"far_fade", Vector2(1.0e6, 2.0e6))
		mat.set_shader_parameter(&"fog_density", 0.0)
		await wait_seconds(0.5)
		await screenshot(String(id).trim_prefix("cumulus_") if id != &"cumulus" else "cumulus")
		for n in nodes:
			n.queue_free()
	DebugConsole.execute("clouds cover 1")


func _spec(id: StringName, i: int) -> CloudSpec:
	var d := ContentRegistry.get_def("clouds", id) as CloudDef
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + i * 7919
	var s := CloudSpec.new()
	s.def = d
	s.width = rng.randf_range(d.width.x, d.width.y)
	s.depth = s.width * d.depth_ratio * rng.randf_range(0.85, 1.15)
	s.tall = rng.randf_range(d.tall.x, d.tall.y)
	s.yaw = rng.randf() * TAU
	s.shape_seed = rng.randi()
	CloudShape.fill(s)
	return s

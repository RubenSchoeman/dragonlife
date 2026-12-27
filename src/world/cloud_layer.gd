class_name CloudLayer
extends Node3D
## Draws the CloudField's clouds round the camera and feeds their shadows to
## the ground shaders (client only; nothing networked or saved). Every live
## cloud hangs under one node moved by the drift, so a frame costs one
## transform. Meshes are built one a frame, nearest first, well before they
## can be seen: far clouds fade into the sky colour behind them (cloud.gdshader)
## and are gone before the camera's far plane, so none pops in. The shadow map is
## repainted on a worker thread when the camera has moved far enough in
## drift space or clouds came or went. See docs/design/clouds.md.

const CLOUD_SHADER := preload("res://src/world/shaders/cloud.gdshader")
## Clouds whose cell middle is this near the camera (m, horizontally) are
## known (shadows, inside tests). Must reach DRAW_RANGE + a cloud's offset in
## its cell and its reach (about 2.2 km) + REFRESH_STEP.
const RANGE := 8800.0
## Clouds with a blob this near the camera (m, horizontally) have a mesh.
const DRAW_RANGE := 6200.0
## Clouds fade into the sky between these distances (m from the camera);
## the camera's far plane is at 6000 m.
const FADE_START := 3800.0
const FADE_END := 5800.0
## The known and drawn clouds are worked out again when the camera has moved
## this far in drift space (m).
const REFRESH_STEP := 400.0
## Repaint the shadow map when its middle is this far from the camera's
## drift-space spot (m).
const SHADOW_REPAINT := 1500.0
## Cloud fog density as a share of the world's (thinner: high clouds would
## wash out).
const FOG_SHARE := 0.36

var field: CloudField
var sky: SkyRig
var clock: WorldClock
## Cloud shadows on the ground (the shadows option).
var shadows := true
var enabled := true

var _root := Node3D.new()
var _material := ShaderMaterial.new()
var _specs := {}  # Vector2i cell -> CloudSpec (filled), wanted cells only
var _nodes := {}  # Vector2i cell -> MeshInstance3D
var _queue: Array[Vector2i] = []
var _focus := Vector3.INF
var _drawable := 0
## Horizontal distance (m) from the camera to the nearest blob of the
## nearest cloud built since reset_nearest_built (tests: none pop in near).
var nearest_built := INF
var _shadow_tex: ImageTexture
var _shadow_corner := Vector2.INF
var _shadow_task := -1
var _shadow_result: Image
var _shadow_pending_corner := Vector2.ZERO
var _shadow_dirty := true
var _faces := 0
var _shadow_strength := 0.0
var _here := Vector3.ZERO


func _init(p_field: CloudField, p_sky: SkyRig, p_clock: WorldClock) -> void:
	field = p_field
	sky = p_sky
	clock = p_clock
	_material.shader = CLOUD_SHADER
	_material.set_shader_parameter(&"far_fade", Vector2(FADE_START, FADE_END))
	_root.name = "Drift"
	add_child(_root)


func _exit_tree() -> void:
	if _shadow_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_shadow_task)
		_shadow_task = -1
	RenderingServer.global_shader_parameter_set(&"cloud_shadow_sun", Vector4(0.0, 0.0, 0.0, CloudShadowMap.GUESS_HEIGHT))


func _process(_delta: float) -> void:
	var t := Time.get_ticks_usec()
	_do_process()
	PerfStats.since(&"clouds", t)


func _do_process() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or not enabled:
		return
	var d2 := field.drift(clock.seconds)
	var drift := Vector3(d2.x, 0.0, d2.y)
	_root.position = drift
	var here := cam.global_position - drift
	if _focus == Vector3.INF or Vector2(here.x - _focus.x, here.z - _focus.z).length() > REFRESH_STEP:
		_focus = here
		_refresh(here)
	_build_some(here)
	_update_fog(here)
	_update_shadow(here, drift)


## Turns clouds on or off (debug `clouds on|off`).
func set_enabled(on: bool) -> void:
	enabled = on
	visible = on
	if not on:
		sky.in_cloud = 0.0
		RenderingServer.global_shader_parameter_set(&"cloud_shadow_sun", Vector4(0.0, 0.0, 0.0, CloudShadowMap.GUESS_HEIGHT))


## Forgets every cloud and builds the sky again (after the cover changed).
func rebuild() -> void:
	for node: Node in _nodes.values():
		node.queue_free()
	_nodes.clear()
	_specs.clear()
	_queue.clear()
	_focus = Vector3.INF
	_drawable = 0
	_shadow_dirty = true


func cloud_count() -> int:
	return _nodes.size()


## Clouds near enough to have a mesh (all built once the queue is empty).
func wanted_count() -> int:
	return _drawable


func face_count() -> int:
	return _faces


## The live clouds' specs (drift space).
func specs() -> Array:
	return _specs.values()


## Drift-space position of world point `p` now.
func to_drift(p: Vector3) -> Vector3:
	var d := field.drift(clock.seconds)
	return p - Vector3(d.x, 0.0, d.y)


## How deep world point `p` is inside a live cloud (0..1).
func inside_at(p: Vector3) -> float:
	var q := to_drift(p)
	var best := 0.0
	for s: CloudSpec in _specs.values():
		var flat := Vector2(q.x - s.center.x, q.z - s.center.z).length()
		if flat > s.reach() or q.y < s.center.y - 5.0 or q.y > s.top() + 5.0:
			continue
		best = maxf(best, s.inside(q))
	return best


## The nearest live cloud of kind `id` (or any kind with &""), or null.
func nearest(p: Vector3, id: StringName = &"") -> CloudSpec:
	var q := to_drift(p)
	var best: CloudSpec = null
	var best_d := INF
	for s: CloudSpec in _specs.values():
		if id != &"" and s.def.id != id:
			continue
		var dist := Vector2(q.x - s.center.x, q.z - s.center.z).length()
		if dist < best_d:
			best_d = dist
			best = s
	return best


## World position of a drift-space point now.
func to_world(drift_point: Vector3) -> Vector3:
	var d := field.drift(clock.seconds)
	return drift_point + Vector3(d.x, 0.0, d.y)


func stats() -> String:
	return "%d clouds drawn (%d wanted), %d faces, cover x%.2f, shadows %s" % [
			_nodes.size(), _specs.size(), _faces, field.cover_scale, "on" if shadows else "off"]


## Shadow state for tests and `clouds stats`: strength now, whether a map is
## up, and the shadow opacity the map holds under world point `p`'s sun ray.
func shadow_info(p: Vector3 = Vector3.INF) -> Dictionary:
	var info := {"strength": snappedf(_shadow_strength, 0.01), "map": _shadow_tex != null, "painting": _shadow_task >= 0}
	if p != Vector3.INF and _shadow_tex != null:
		var sun := sky.to_sun()
		var q := to_drift(p)
		var h := CloudShadowMap.GUESS_HEIGHT
		var at := Vector2(q.x, q.z) + Vector2(sun.x, sun.z) / maxf(sun.y, 0.05) * (h - q.y)
		info["opacity"] = snappedf(CloudShadowMap.opacity_at(_shadow_result, _shadow_corner, at.x, at.y), 0.01)
	return info


func _refresh(here: Vector3) -> void:
	var wanted := {}
	for c in field.cells_near(here.x, here.z, RANGE):
		wanted[c] = true
	for c: Vector2i in _specs.keys():
		if not wanted.has(c):
			_specs.erase(c)
			_shadow_dirty = true
			_free_node(c)
	for c: Vector2i in wanted:
		if _specs.has(c):
			continue
		var s := field.spec_at(c)
		if s == null:
			continue
		CloudShape.fill(s)
		_specs[c] = s
		_shadow_dirty = true
	_queue.clear()
	_drawable = 0
	for c: Vector2i in _specs:
		var s: CloudSpec = _specs[c]
		if _flat_distance(s, here) - s.reach() < DRAW_RANGE:
			_drawable += 1
			if not _nodes.has(c):
				_queue.append(c)
		else:
			_free_node(c)
	_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _flat_distance(_specs[a], here) < _flat_distance(_specs[b], here))


static func _flat_distance(s: CloudSpec, p: Vector3) -> float:
	return Vector2(p.x - s.center.x, p.z - s.center.z).length()


func _free_node(c: Vector2i) -> void:
	if not _nodes.has(c):
		return
	_faces -= CloudMeshes.face_count(_nodes[c].get_meta(&"spec"))
	(_nodes[c] as Node).queue_free()
	_nodes.erase(c)


func _build_some(here: Vector3) -> void:
	_here = here
	if _queue.is_empty():
		return
	var c: Vector2i = _queue.pop_front()
	if not _specs.has(c) or _nodes.has(c):
		return
	var s: CloudSpec = _specs[c]
	nearest_built = minf(nearest_built, _flat_distance(s, _here) - s.reach())
	var node := MeshInstance3D.new()
	node.mesh = CloudMeshes.build(s)
	node.material_override = _material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = s.center
	node.rotation.y = s.yaw
	node.set_meta(&"spec", s)
	_root.add_child(node)
	_nodes[c] = node
	_faces += CloudMeshes.face_count(s)


func _update_fog(here: Vector3) -> void:
	var inside := 0.0
	for s: CloudSpec in _specs.values():
		var flat := Vector2(here.x - s.center.x, here.z - s.center.z).length()
		if flat > s.reach() or here.y < s.center.y - 5.0 or here.y > s.top() + 5.0:
			continue
		inside = maxf(inside, s.inside(here))
	sky.in_cloud = inside
	var fog := sky.horizon_color()
	_material.set_shader_parameter(&"fog_color", Color(fog.r, fog.g, fog.b))
	var top := sky.top_color()
	_material.set_shader_parameter(&"sky_top", Color(top.r, top.g, top.b))
	_material.set_shader_parameter(&"sky_curve", sky.sky_curve())
	_material.set_shader_parameter(&"fog_density", sky.environment.fog_density * FOG_SHARE)


func _update_shadow(here: Vector3, drift: Vector3) -> void:
	var sun := sky.to_sun()
	var strength := 0.0
	if shadows and sun.y > 0.05:
		strength = smoothstep(0.06, 0.3, sun.y) * clock.daylight()
	if _shadow_task >= 0 and WorkerThreadPool.is_task_completed(_shadow_task):
		WorkerThreadPool.wait_for_task_completion(_shadow_task)
		_shadow_task = -1
		if _shadow_tex == null:
			_shadow_tex = ImageTexture.create_from_image(_shadow_result)
			RenderingServer.global_shader_parameter_set(&"cloud_shadow_map", _shadow_tex)
		else:
			_shadow_tex.update(_shadow_result)
		_shadow_corner = _shadow_pending_corner
	# The map's middle sits where the sun's rays from the ground round the
	# camera meet the clouds.
	var offset := Vector2(sun.x, sun.z) / maxf(sun.y, 0.2) * CloudShadowMap.GUESS_HEIGHT
	var want := Vector2(here.x, here.z) + offset
	var mid := _shadow_corner + Vector2.ONE * CloudShadowMap.SIZE * 0.5
	if _shadow_task < 0 and (_shadow_dirty or _shadow_corner == Vector2.INF or mid.distance_to(want) > SHADOW_REPAINT):
		_shadow_dirty = false
		_start_paint(want - Vector2.ONE * CloudShadowMap.SIZE * 0.5)
	if _shadow_tex == null:
		strength = 0.0
	_shadow_strength = strength
	var corner := _shadow_corner if _shadow_corner != Vector2.INF else Vector2.ZERO
	RenderingServer.global_shader_parameter_set(&"cloud_shadow_rect", Vector4(
			corner.x + drift.x, corner.y + drift.z, 1.0 / CloudShadowMap.SIZE, CloudShadowMap.HEIGHT_SCALE))
	var sy := maxf(sun.y, 0.05)
	RenderingServer.global_shader_parameter_set(&"cloud_shadow_sun", Vector4(
			sun.x / sy, sun.z / sy, strength, CloudShadowMap.GUESS_HEIGHT))


func _start_paint(corner: Vector2) -> void:
	var casters: Array = []
	for s: CloudSpec in _specs.values():
		if s.def.casts_shadow():
			casters.append(s)
	_shadow_pending_corner = corner
	_shadow_task = WorkerThreadPool.add_task(func() -> void:
		_shadow_result = CloudShadowMap.paint(casters, corner), false, "cloud shadow")

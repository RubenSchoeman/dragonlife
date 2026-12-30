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
## A cloud that forms or melts away in sight (the weather changed) grows or
## shrinks over this many seconds.
const GROW_SECONDS := 25.0
## How often the weather is looked at (s).
const WEATHER_EVERY := 1.0
## Repaint the shadow map when its middle is this far from the camera's
## drift-space spot (m).
const SHADOW_REPAINT := 1500.0
## Cloud fog density as a share of the world's (thinner: high clouds would
## wash out).
const FOG_SHARE := 0.36
## Seconds between repaints of the shadow map while a storm is in range.
const STORM_SHADOW_EVERY := 2.0

var field: CloudField
var sky: SkyRig
var clock: WorldClock
## Cloud shadows on the ground (the shadows option).
var shadows := true
var enabled := true
## The weather (null: none); WeatherLayer sets shadow_scale (overcast: weak).
var weather: WeatherState
var shadow_scale := 1.0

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
var _applied: WeatherMix
var _since_weather := INF
var _grow_cells := {}  # cells whose cloud forms in sight: built small
## Clouds spawned from the console (`clouds spawn`), not from the field.
var _extra_specs: Array[CloudSpec] = []
var _extra_nodes: Array[MeshInstance3D] = []
var _extra_queue: Array[CloudSpec] = []
## `clouds bench`: phase (0 idle, 1 settle on, 2 measure on, 3 settle off,
## 4 measure off), time in the phase, seconds to measure each way, frames.
var _bench_phase := 0
var _bench_t := 0.0
var _bench_seconds := 5.0
var _bench_on := PackedFloat32Array()
var _bench_off := PackedFloat32Array()
var _bench_draws := 0
var _changing := {}  # MeshInstance3D -> Vector2(+1 growing / -1 shrinking, size 0..1)
## The storm (World.storm; null: none drawn). Its clouds hang under
## `_storm_root`, moved to its middle and turned to its heading every frame.
var storm: StormState
var _storm_root := Node3D.new()
var _storm_key := -1
var _storm_specs: Array[CloudSpec] = []  # storm space, filled ones first
var _storm_filled := 0
var _storm_nodes := {}  # index in _storm_specs -> MeshInstance3D
var _storm_queue: Array[int] = []
var _storm_look := INF
var _storm_scale := -1.0
var _storm_shadow_t := 0.0


func _init(p_field: CloudField, p_sky: SkyRig, p_clock: WorldClock) -> void:
	field = p_field
	sky = p_sky
	clock = p_clock
	_material.shader = CLOUD_SHADER
	_material.set_shader_parameter(&"far_fade", Vector2(FADE_START, FADE_END))
	_root.name = "Drift"
	add_child(_root)
	_storm_root.name = "Storm"
	add_child(_storm_root)


func _exit_tree() -> void:
	if _shadow_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_shadow_task)
		_shadow_task = -1
	RenderingServer.global_shader_parameter_set(&"cloud_shadow_sun", Vector4(0.0, 0.0, 0.0, CloudShadowMap.GUESS_HEIGHT))


func _process(delta: float) -> void:
	_bench_step(delta)
	var t := Time.get_ticks_usec()
	_do_process(delta)
	PerfStats.since(&"clouds", t)


func _do_process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or not enabled:
		return
	var d2 := field.drift(clock.seconds)
	var drift := Vector3(d2.x, 0.0, d2.y)
	_root.position = drift
	var here := cam.global_position - drift
	_since_weather += delta
	var weather_moved := false
	if weather != null and _since_weather >= WEATHER_EVERY:
		_since_weather = 0.0
		var m := weather.mix_at(clock.seconds)
		if _applied == null or _differs(m, _applied):
			_applied = m
			field.weather = m
			weather_moved = _focus != Vector3.INF
	if weather_moved or _focus == Vector3.INF or Vector2(here.x - _focus.x, here.z - _focus.z).length() > REFRESH_STEP:
		_focus = here
		_refresh(here, weather_moved)
	_build_some(here)
	_build_extra()
	_update_storm(cam.global_position, delta)
	_animate(delta)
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
	for node: Node in _changing:
		if is_instance_valid(node):
			node.queue_free()
	_changing.clear()
	_grow_cells.clear()
	_nodes.clear()
	_specs.clear()
	_queue.clear()
	_focus = Vector3.INF
	_drawable = 0
	_faces = 0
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


## The drift now (x, 0, z): world = drift space + this.
func drift_offset() -> Vector3:
	var d := field.drift(clock.seconds)
	return Vector3(d.x, 0.0, d.y)


func stats() -> String:
	var missing := 0
	for c: Vector2i in _specs:
		if not _nodes.has(c) and _flat_distance(_specs[c], _focus) - (_specs[c] as CloudSpec).reach() < DRAW_RANGE:
			missing += 1
	return "%d storm clouds drawn (%d known, %d queued), " % [_storm_nodes.size(), _storm_filled, _storm_queue.size()] + "%d spawned, " % _extra_nodes.size() + "%d clouds drawn (%d wanted, %d known, %d queued, %d missing, %d changing), %d faces, cover x%.2f, shadows %s" % [
			_nodes.size(), _drawable, _specs.size(), _queue.size(), missing, _changing.size(), _faces, field.cover_scale, "on" if shadows else "off"]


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


## Works out the known and drawn clouds round `here`. With `weather` (the
## weather changed) every known cell is looked at again: a cloud that went
## or changed kind melts away, a new one forms, slowly where it is in sight.
func _refresh(here: Vector3, weather_changed: bool = false) -> void:
	var wanted := {}
	for c in field.cells_near(here.x, here.z, RANGE):
		wanted[c] = true
	for c: Vector2i in _specs.keys():
		if not wanted.has(c):
			_specs.erase(c)
			_shadow_dirty = true
			_free_node(c)
	for c: Vector2i in wanted:
		if _specs.has(c) and not weather_changed:
			continue
		var s := field.spec_at(c)
		var old: CloudSpec = _specs.get(c)
		if old != null and s != null and old.def == s.def:
			continue
		if old != null:
			_specs.erase(c)
			_free_node(c, _in_sight(old, here))
			_shadow_dirty = true
		if s == null:
			continue
		CloudShape.fill(s)
		_specs[c] = s
		_shadow_dirty = true
		if weather_changed and _in_sight(s, here):
			_grow_cells[c] = true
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


## Frees cell `c`'s mesh, or with `shrink` lets it melt away first.
func _free_node(c: Vector2i, shrink: bool = false) -> void:
	_grow_cells.erase(c)
	if not _nodes.has(c):
		return
	var node: MeshInstance3D = _nodes[c]
	_nodes.erase(c)
	if shrink:
		var size: float = (_changing[node] as Vector2).y if _changing.has(node) else 1.0
		_changing[node] = Vector2(-1.0, size)
		return
	_changing.erase(node)
	_faces -= CloudMeshes.face_count(node.get_meta(&"spec"))
	node.queue_free()


func _in_sight(s: CloudSpec, here: Vector3) -> bool:
	return _flat_distance(s, here) - s.reach() < FADE_END


func _animate(delta: float) -> void:
	if _changing.is_empty():
		return
	var step := delta / GROW_SECONDS
	for node: MeshInstance3D in _changing.keys():
		var state: Vector2 = _changing[node]
		var dir := state.x
		var k := clampf(state.y + dir * step, 0.0, 1.0)
		_changing[node] = Vector2(dir, k)
		node.scale = Vector3.ONE * maxf(k, 0.001)
		if dir > 0.0 and k >= 1.0:
			_changing.erase(node)
		elif dir < 0.0 and k <= 0.0:
			_changing.erase(node)
			_faces -= CloudMeshes.face_count(node.get_meta(&"spec"))
			node.queue_free()


## Whether the weather moved enough to look at the clouds again.
static func _differs(a: WeatherMix, b: WeatherMix) -> bool:
	if absf(a.cover - b.cover) > 0.03:
		return true
	for k: StringName in a.kinds:
		if absf(a.kind(k) - b.kind(k)) > 0.05:
			return true
	for k: StringName in b.kinds:
		if absf(a.kind(k) - b.kind(k)) > 0.05:
			return true
	return false


func _build_some(here: Vector3) -> void:
	_here = here
	if _queue.is_empty():
		return
	var c: Vector2i = _queue.pop_front()
	if not _specs.has(c) or _nodes.has(c):
		return
	var s: CloudSpec = _specs[c]
	var node := MeshInstance3D.new()
	node.mesh = CloudMeshes.build(s)
	node.material_override = _material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = s.center
	node.rotation.y = s.yaw
	node.set_meta(&"spec", s)
	if _grow_cells.has(c):
		_grow_cells.erase(c)
		node.scale = Vector3.ONE * 0.001
		_changing[node] = Vector2(1.0, 0.0)
	else:
		nearest_built = minf(nearest_built, _flat_distance(s, _here) - s.reach())
	_root.add_child(node)
	_nodes[c] = node
	_faces += CloudMeshes.face_count(s)


func _update_fog(here: Vector3) -> void:
	var inside := 0.0
	for s: CloudSpec in _specs.values() + _extra_specs:
		var flat := Vector2(here.x - s.center.x, here.z - s.center.z).length()
		if flat > s.reach() or here.y < s.center.y - 5.0 or here.y > s.top() + 5.0:
			continue
		inside = maxf(inside, s.inside(here))
	inside = maxf(inside, storm_inside_at(here + drift_offset()))
	sky.in_cloud = inside
	copy_sky_params(_material)


## Sets a cloud_common.gdshaderinc material's sky, haze and fade uniforms.
func copy_sky_params(m: ShaderMaterial) -> void:
	var fog := sky.horizon_color()
	m.set_shader_parameter(&"fog_color", Color(fog.r, fog.g, fog.b))
	var top := sky.top_color()
	m.set_shader_parameter(&"sky_top", Color(top.r, top.g, top.b))
	m.set_shader_parameter(&"sky_curve", sky.sky_curve())
	m.set_shader_parameter(&"fog_density", sky.environment.fog_density * FOG_SHARE)
	m.set_shader_parameter(&"far_fade", Vector2(FADE_START, FADE_END))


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
	strength *= shadow_scale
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
	for s: CloudSpec in _specs.values() + _extra_specs:
		if s.def.casts_shadow():
			casters.append(s)
	casters.append_array(_storm_casters())
	_shadow_pending_corner = corner
	_shadow_task = WorkerThreadPool.add_task(func() -> void:
		_shadow_result = CloudShadowMap.paint(casters, corner), false, "cloud shadow")


## Spawns `count` clouds of kind `id` at random spots up to `radius` m round
## world point `around` (console `clouds spawn`, for measuring). They drift
## with the others; built two a frame. Returns how many were queued.
func spawn(count: int, id: StringName, around: Vector3, radius: float) -> int:
	var def := ContentRegistry.get_def("clouds", id) as CloudDef
	if def == null:
		return 0
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var at := to_drift(around)
	for i in count:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf_range(0.02, 1.0)) * radius
		var s := CloudSpec.new()
		s.def = def
		s.width = rng.randf_range(def.width.x, def.width.y)
		s.depth = s.width * def.depth_ratio * rng.randf_range(0.85, 1.15)
		s.tall = rng.randf_range(def.tall.x, def.tall.y)
		s.center = Vector3(at.x + cos(a) * r, rng.randf_range(def.base_height.x, def.base_height.y), at.z + sin(a) * r)
		s.yaw = rng.randf() * TAU
		s.shape_seed = rng.randi()
		s.wind_angle = field.wind_angle()
		CloudShape.fill(s)
		_extra_specs.append(s)
		_extra_queue.append(s)
	_shadow_dirty = true
	return count


## Removes the spawned clouds. Returns how many there were.
func clear_extra() -> int:
	var n := _extra_specs.size()
	for node in _extra_nodes:
		_faces -= CloudMeshes.face_count(node.get_meta(&"spec"))
		node.queue_free()
	_extra_nodes.clear()
	_extra_specs.clear()
	_extra_queue.clear()
	_shadow_dirty = true
	return n


func extra_count() -> int:
	return _extra_specs.size()


## Spawned clouds still waiting for their mesh.
func extra_waiting() -> int:
	return _extra_queue.size()


func _build_extra() -> void:
	for i in mini(2, _extra_queue.size()):
		var s: CloudSpec = _extra_queue.pop_front()
		var node := MeshInstance3D.new()
		node.mesh = CloudMeshes.build(s)
		node.material_override = _material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.position = s.center
		node.rotation.y = s.yaw
		node.set_meta(&"spec", s)
		_root.add_child(node)
		_extra_nodes.append(node)
		_faces += CloudMeshes.face_count(s)


## Starts `clouds bench`: the frame time with clouds on, then off, each for
## `seconds`; the result is posted to the console. Waits for spawned clouds
## to be built first. False when one is already running.
func start_bench(seconds: float) -> bool:
	if _bench_phase != 0:
		return false
	_bench_seconds = clampf(seconds, 1.0, 60.0)
	_bench_on.clear()
	_bench_off.clear()
	_bench_draws = 0
	_bench_phase = 1
	_bench_t = 0.0
	return true


func is_benching() -> bool:
	return _bench_phase != 0


func _bench_step(delta: float) -> void:
	if _bench_phase == 0:
		return
	_bench_t += delta
	match _bench_phase:
		1:
			if not _extra_queue.is_empty() or not _queue.is_empty():
				_bench_t = 0.0
			elif _bench_t > 1.0:
				_bench_phase = 2
				_bench_t = 0.0
		2:
			_bench_on.append(delta * 1000.0)
			_bench_draws = maxi(_bench_draws, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			if _bench_t >= _bench_seconds:
				set_enabled(false)
				_bench_phase = 3
				_bench_t = 0.0
		3:
			if _bench_t > 1.0:
				_bench_phase = 4
				_bench_t = 0.0
		4:
			_bench_off.append(delta * 1000.0)
			if _bench_t >= _bench_seconds:
				set_enabled(true)
				_bench_phase = 0
				DebugConsole.post(bench_report())


## The last bench's numbers as text.
func bench_report() -> String:
	var on := _frame_stats(_bench_on)
	var off := _frame_stats(_bench_off)
	if on.is_empty() or off.is_empty():
		return "No bench yet (clouds bench [seconds])"
	return "Clouds bench (%d drawn + %d spawned, %d faces): with clouds %.2f ms (%d fps, 99%% %.2f ms), without %.2f ms (%d fps, 99%% %.2f ms): clouds cost %.2f ms a frame" % [
			_nodes.size(), _extra_nodes.size(), _faces, on["avg"], roundi(1000.0 / on["avg"]), on["p99"],
			off["avg"], roundi(1000.0 / off["avg"]), off["p99"], on["avg"] - off["avg"]]


static func _frame_stats(frames: PackedFloat32Array) -> Dictionary:
	if frames.is_empty():
		return {}
	var sorted := frames.duplicate()
	sorted.sort()
	var total := 0.0
	for f in frames:
		total += f
	return {"avg": total / frames.size(), "p99": sorted[mini(sorted.size() - 1, int(sorted.size() * 0.99))]}


# --- The storm's clouds (docs/design/storms.md, "Clouds") ----------------------

## Storm clouds made so far (blobs filled), and with a mesh.
func storm_known() -> int:
	return _storm_filled


func storm_drawn() -> int:
	return _storm_nodes.size()


## How far the storm's clouds are faded in (1) or out (0); -1: none.
func storm_presence() -> float:
	return _storm_scale


## The drawn storm clouds' sizes (all 1: they fade, they do not shrink).
func storm_node_scales() -> Array:
	var out := []
	for node: MeshInstance3D in _storm_nodes.values():
		out.append(node.scale.x)
	return out


## Storm clouds waiting for a mesh.
func storm_waiting() -> int:
	return _storm_queue.size() + (_storm_specs.size() - _storm_filled)


## How deep world point `p` is inside a storm cloud (0..1).
func storm_inside_at(p: Vector3) -> float:
	if storm == null or _storm_filled == 0 or not storm.is_on(clock.seconds):
		return 0.0
	var l := storm.to_local(Vector2(p.x, p.z), clock.seconds)
	var q := Vector3(l.x, p.y, l.y)
	var best := 0.0
	for i in _storm_filled:
		var s := _storm_specs[i]
		if Vector2(q.x - s.center.x, q.z - s.center.z).length() > s.reach():
			continue
		if q.y < s.center.y - 5.0 or q.y > s.top() + 5.0:
			continue
		best = maxf(best, s.inside(q))
	# A cloud fading in or out is thinner inside.
	return best * maxf(_storm_scale, 0.0)


func _update_storm(cam: Vector3, delta: float) -> void:
	var now := clock.seconds
	var on := storm != null and storm.is_on(now)
	var key := hash([storm.storm_seed, storm.start, storm.def.id]) if on else -1
	if key != _storm_key:
		_clear_storm()
		_storm_key = key
		if on:
			_storm_specs = StormClouds.specs(storm)
			# Nearest the camera first, so what is seen is made first.
			var here := storm.to_local(Vector2(cam.x, cam.z), now)
			_storm_specs.sort_custom(func(a: CloudSpec, b: CloudSpec) -> bool:
				return Vector2(a.center.x, a.center.z).distance_squared_to(here) < Vector2(b.center.x, b.center.z).distance_squared_to(here))
	if not on:
		return
	var c := storm.centre_at(now)
	_storm_root.position = Vector3(c.x, 0.0, c.y)
	_storm_root.rotation.y = -storm.angle
	# Fill a few a frame (a tower takes a moment).
	var fill_until := mini(_storm_filled + 3, _storm_specs.size())
	while _storm_filled < fill_until:
		CloudShape.fill(_storm_specs[_storm_filled])
		_storm_filled += 1
		_shadow_dirty = true
		_storm_look = INF
	# Fading in at the start and out at the end, into the sky behind (not
	# shrinking: shrunk clouds looked as if they ran off every way).
	var k := smoothstep(0.0, 1.0, storm.ramp(now))
	if absf(k - _storm_scale) > 0.002:
		_storm_scale = k
		for node: MeshInstance3D in _storm_nodes.values():
			node.set_instance_shader_parameter(&"presence", k)
	var here := storm.to_local(Vector2(cam.x, cam.z), now)
	_storm_look += delta
	if _storm_look > 0.5:
		_storm_look = 0.0
		_storm_queue.clear()
		for i in _storm_filled:
			var s := _storm_specs[i]
			var dist := Vector2(here.x - s.center.x, here.y - s.center.z).length() - s.reach()
			if dist < DRAW_RANGE:
				if not _storm_nodes.has(i):
					_storm_queue.append(i)
			elif dist > DRAW_RANGE + REFRESH_STEP and _storm_nodes.has(i):
				var node: MeshInstance3D = _storm_nodes[i]
				_storm_nodes.erase(i)
				_faces -= CloudMeshes.face_count(s)
				node.queue_free()
		_storm_queue.sort_custom(func(a: int, b: int) -> bool:
			return Vector2(_storm_specs[a].center.x, _storm_specs[a].center.z).distance_squared_to(here) \
					< Vector2(_storm_specs[b].center.x, _storm_specs[b].center.z).distance_squared_to(here))
	for n in mini(2, _storm_queue.size()):
		var i: int = _storm_queue.pop_front()
		if _storm_nodes.has(i):
			continue
		var s := _storm_specs[i]
		var node := MeshInstance3D.new()
		node.mesh = CloudMeshes.build(s)
		node.material_override = _material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.position = s.center
		node.rotation.y = s.yaw
		node.set_instance_shader_parameter(&"presence", maxf(_storm_scale, 0.0))
		node.set_instance_shader_parameter(&"haze_ratio", s.def.haze)
		node.set_meta(&"spec", s)
		_storm_root.add_child(node)
		_storm_nodes[i] = node
		_faces += CloudMeshes.face_count(s)
	# The storm and the drift move apart: repaint its shadows now and then
	# while it is in range.
	_storm_shadow_t += delta
	if _storm_shadow_t > STORM_SHADOW_EVERY and storm.distance_to(Vector2(cam.x, cam.z), now) < RANGE:
		_storm_shadow_t = 0.0
		_shadow_dirty = true


func _clear_storm() -> void:
	for i: int in _storm_nodes:
		var node: MeshInstance3D = _storm_nodes[i]
		_faces -= CloudMeshes.face_count(node.get_meta(&"spec"))
		node.queue_free()
	if not _storm_specs.is_empty():
		_shadow_dirty = true
	_storm_nodes.clear()
	_storm_queue.clear()
	_storm_specs.clear()
	_storm_filled = 0
	_storm_scale = -1.0
	_storm_look = INF


## The storm's shadow-casting clouds at their drift-space spot now.
func _storm_casters() -> Array:
	var out := []
	if storm == null or _storm_filled == 0 or not storm.is_on(clock.seconds):
		return out
	var now := clock.seconds
	var drift := drift_offset()
	for i in _storm_filled:
		var s := _storm_specs[i]
		if s.def.casts_shadow():
			var m := s.moved(storm.to_world(s.center, now) - drift, s.yaw - storm.angle)
			m.shadow_scale = maxf(_storm_scale, 0.0)
			out.append(m)
	return out

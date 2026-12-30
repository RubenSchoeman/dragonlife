class_name FrameProbe
extends Node
## Splits every frame of a perf run into what the main thread did, by
## clocking the engine's own steps (tests only; docs/PERFORMANCE.md):
##   process   every node's _process (game scripts, the voxel engine's main-thread work)
##   deferred  after them: deferred calls, freed nodes
##   draw      the renderer, with any wait for the graphics card
##   physics   the physics ticks of the frame (scripts and the physics server)
##   other     the rest (input, audio, the window system)
## They add up to the frame. Beside them: the renderer's own CPU and GPU
## time and the parts PerfStats measures.

## The PerfStats parts that run in `process`, each once (not those inside
## another). `process` less these is `native`: the voxel engine's main-thread
## work and anything not measured. Parts named later_* run in `deferred`.
const PROCESS_PARTS: Array[StringName] = [&"world_focus", &"sky", &"clouds", &"weather", &"forest_fog", &"cave_sense",
		&"ancient_trees", &"castles", &"farms", &"roads", &"items", &"animal_views", &"dragon_anim", &"dragon_pose", &"dragon_sounds",
		&"ambience", &"music", &"hud"]
const STEPS: Array[String] = ["process", "deferred", "draw", "physics", "other"]

## One entry a frame: {"ms", the STEPS in ms, "cpu_render", "gpu", "ticks", "parts"}.
var frames: Array[Dictionary] = []
var recording := false
## The voxel terrain, for its own main-thread times (null: none).
var terrain: VoxelLodTerrain

var _first := Marker.new()
var _last := Marker.new()
var _start := 0
var _post_draw := 0
var _pre_draw := 0
var _phys_begin := 0
var _ticks := 0


## Notes when its turn in the frame came.
class Marker extends Node:
	var at := 0

	func _process(_delta: float) -> void:
		at = Time.get_ticks_usec()


func _ready() -> void:
	_first.process_priority = -1000000
	_last.process_priority = 1000000
	add_child(_first)
	add_child(_last)
	get_tree().process_frame.connect(_on_frame)
	get_tree().physics_frame.connect(_on_physics)
	RenderingServer.frame_pre_draw.connect(func() -> void: _pre_draw = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func() -> void: _post_draw = Time.get_ticks_usec())
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


func begin() -> void:
	frames.clear()
	_start = 0
	recording = true


func end() -> Array[Dictionary]:
	recording = false
	return frames


func _on_physics() -> void:
	if _ticks == 0:
		_phys_begin = Time.get_ticks_usec()
	_ticks += 1


## A new frame's process step begins: the frame before it is complete.
func _on_frame() -> void:
	var now := Time.get_ticks_usec()
	var parts := PerfStats.frame_parts()
	if recording and _start > 0:
		var rid := get_viewport().get_viewport_rid()
		var physics := now - _phys_begin if _ticks > 0 else 0
		var process := _last.at - _start
		var deferred := _pre_draw - _last.at
		var draw := _post_draw - _pre_draw
		var total := now - _start
		var top := {}
		var scripts := 0
		var later := 0
		for part: StringName in parts:
			if PROCESS_PARTS.has(part):
				scripts += int(parts[part])
			elif String(part).begins_with("later_"):
				later += int(parts[part])
			if int(parts[part]) >= 300:
				top[part] = snappedf(int(parts[part]) / 1000.0, 0.01)
		frames.append({
			"ms": total / 1000.0,
			"process": process / 1000.0,
			"deferred": deferred / 1000.0,
			"draw": draw / 1000.0,
			"physics": physics / 1000.0,
			"other": (total - process - deferred - draw - physics) / 1000.0,
			"cpu_render": RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu(),
			"gpu": RenderingServer.viewport_get_measured_render_time_gpu(rid),
			"scripts": scripts / 1000.0,
			"native": (process - scripts) / 1000.0,
			"later": later / 1000.0,
			"ticks": _ticks,
			"parts": top,
			"voxel": _voxel_times(),
		})
	_ticks = 0
	_start = now


## What the voxel terrain says its own last update took (ms, 0.2 or more),
## and the blocks waiting for work.
func _voxel_times() -> Dictionary:
	var out := {}
	if terrain == null:
		return out
	var st: Dictionary = terrain.get_statistics()
	for k: String in st:
		if st[k] is int or st[k] is float:
			if k.begins_with("time_"):
				if float(st[k]) >= 200.0:
					out[k.trim_prefix("time_")] = snappedf(float(st[k]) / 1000.0, 0.01)
			elif float(st[k]) > 0.0:
				out[k] = st[k]
	return out


## Averages, percentiles and the slowest frames of `list`.
static func summary(list: Array[Dictionary], limit_ms: float = 16.7) -> Dictionary:
	var out := {"frames": list.size()}
	if list.is_empty():
		return out
	var ms := PackedFloat32Array()
	var gpu := PackedFloat32Array()
	var total := 0.0
	var over := 0
	var over_33 := 0
	var over_25 := 0  # with vsync on: a picture surely missed
	for f in list:
		ms.append(f["ms"])
		gpu.append(f["gpu"])
		total += f["ms"]
		over += 1 if f["ms"] > limit_ms else 0
		over_33 += 1 if f["ms"] > 33.4 else 0
		over_25 += 1 if f["ms"] > 25.0 else 0
	ms.sort()
	gpu.sort()
	var n := list.size()
	out["seconds"] = snappedf(total / 1000.0, 0.01)
	out["avg_ms"] = snappedf(total / n, 0.01)
	out["p50_ms"] = snappedf(ms[n / 2], 0.01)
	out["p95_ms"] = snappedf(ms[int(n * 0.95)], 0.01)
	out["p99_ms"] = snappedf(ms[int(n * 0.99)], 0.01)
	out["worst_ms"] = snappedf(ms[-1], 0.1)
	out["over_16_7_per_s"] = snappedf(over / (total / 1000.0), 0.01)
	out["over_25_per_s"] = snappedf(over_25 / (total / 1000.0), 0.01)
	out["over_33_per_s"] = snappedf(over_33 / (total / 1000.0), 0.01)
	out["gpu_p95_ms"] = snappedf(gpu[int(n * 0.95)], 0.01)
	var keys: Array[String] = STEPS.duplicate()
	keys.append_array(["scripts", "native", "later", "cpu_render", "gpu"])
	var slow: Array[Dictionary] = list.filter(func(f: Dictionary) -> bool: return f["ms"] > limit_ms)
	for key in keys:
		out["avg_" + key] = _mean(list, key)
		if not slow.is_empty():
			out["slow_" + key] = _mean(slow, key)
	slow.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["ms"] > b["ms"])
	var worst := []
	for f in slow.slice(0, 12):
		var e := {}
		for key: String in f:
			e[key] = snappedf(f[key], 0.01) if f[key] is float else f[key]
		worst.append(e)
	out["slowest"] = worst
	return out


static func _mean(list: Array[Dictionary], key: String) -> float:
	var sum := 0.0
	for f in list:
		sum += f[key]
	return snappedf(sum / list.size(), 0.01)

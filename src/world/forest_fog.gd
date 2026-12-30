class_name ForestFog
extends MeshInstance3D
## Draws the fog in the woods on nights after rain (client only): one
## screen-filling quad whose shader walks from the camera to what is behind
## each pixel and adds up the fog on the way. Hidden, and so free, whenever
## there is none. How thick it is comes from World.fog (FogState). A wing gust blows a gap in it (`gust`). FogRules says when
## and where; see docs/design/forest_fog.md.

const SHADER := preload("res://src/world/shaders/forest_fog.gdshader")
const MAX_GUSTS := 8
## The fog thickens and thins no faster than this (share a second), however
## the weather jumps.
const GLIDE := 0.12
## Seen from higher over the ground than this (m) it is not drawn.
const HIDE_ABOVE := 1100.0
## Colour (sRGB) of the fog's underside and top on a night with no moon, and
## how much brighter the moon, the last daylight and night vision make it.
const LOW := Color(0.12, 0.15, 0.2)
const TOP := Color(0.22, 0.27, 0.34)
const DAY := Color(0.62, 0.66, 0.72)
const SEEN := Color(0.42, 0.43, 0.45)

var world: World
## How thick the fog in the woods is now, 0..1.
var level := 0.0
## Gusts blown into the fog (for tests).
var gusts_made := 0

var _mat := ShaderMaterial.new()
var _since := INF
## The thickness it glides to.
var _target := 0.0
## [start, direction, length, age] of the gusts whose gap is still open.
var _gusts: Array[Array] = []
var _drift := Vector2.ZERO
var _wind: WindField


func _init(p_world: World) -> void:
	world = p_world
	_wind = WindField.new(p_world.world_seed)
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	mesh = quad
	_mat.shader = SHADER
	# Over the water (World._add_water), under everything else see-through,
	# which leaves no depth to tell how much fog is before it.
	_mat.render_priority = -1
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -100000.0, Vector3.ONE * 200000.0)
	visible = false


func _process(delta: float) -> void:
	var t := Time.get_ticks_usec()
	_do_process(delta)
	PerfStats.since(&"forest_fog", t)


func _do_process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	var now := world.clock.seconds
	_since += delta
	if _since >= FogState.LOOK_EVERY or world.fog.forced >= 0.0:
		_since = 0.0
		_target = world.fog.level_at(Vector2(at.x, at.z))
	level = _target if world.fog.forced >= 0.0 else move_toward(level, _target, GLIDE * delta)
	_age_gusts(delta)
	_drift += _wind.at(now) * 2.5 * delta
	var here := level * (1.0 - world.sky.in_cave)
	visible = here > 0.005 and at.y - world.shape.height_at(at.x, at.z) < HIDE_ABOVE
	if not visible:
		return
	_mat.set_shader_parameter(&"amount", here)
	_mat.set_shader_parameter(&"woods_min", 1.0 if world.fog.everywhere else 0.0)
	_mat.set_shader_parameter(&"drift", _drift)
	_send_colors()
	_send_gusts()


## A wing gust from `chest` along `dir` (GustRules.axis) reaching `reach`
## metres: it blows a gap in the fog that closes again after a while.
func gust(chest: Vector3, dir: Vector3, reach: float) -> void:
	if level <= 0.0:
		return
	gusts_made += 1
	if _gusts.size() >= MAX_GUSTS:
		_gusts.pop_front()
	var gap := FogRules.gust_gap(chest, dir, reach)
	gap.append(0.0)
	_gusts.append(gap)


## Gaps in the fog still open.
func open_gusts() -> int:
	return _gusts.size()


func stats() -> String:
	return "drawn %.2f, %d gaps" % [level, _gusts.size()] if visible else "not drawn"


func _send_colors() -> void:
	var sky := world.sky
	var moon := clampf(sky.light.light_energy / SkyRig.MOON_ENERGY, 0.0, 1.0) if world.clock.is_night() else 1.0
	var day := world.clock.daylight()
	var bright := lerpf(0.75, 1.1, moon) + sky.flash
	var low := (LOW * bright).lerp(DAY * 0.8, day).lerp(SEEN * 0.8, sky.night_vision)
	var top := (TOP * bright).lerp(DAY, day).lerp(SEEN, sky.night_vision)
	_mat.set_shader_parameter(&"low_color", low)
	_mat.set_shader_parameter(&"top_color", top)


func _age_gusts(delta: float) -> void:
	for g in _gusts:
		g[3] += delta
	while not _gusts.is_empty() and float(_gusts[0][3]) >= FogRules.gust_seconds():
		_gusts.pop_front()


func _send_gusts() -> void:
	var from := PackedVector4Array()
	var to := PackedVector4Array()
	for g in _gusts:
		var start: Vector3 = g[0]
		var dir: Vector3 = g[1]
		var length: float = g[2]
		var end := start + dir * length * FogRules.gust_front(g[3])
		from.append(Vector4(start.x, start.y, start.z, length * FogRules.GUST_WIDTH))
		to.append(Vector4(end.x, end.y, end.z, FogRules.gust_clear(g[3])))
	from.resize(MAX_GUSTS)
	to.resize(MAX_GUSTS)
	_mat.set_shader_parameter(&"gust_count", _gusts.size())
	_mat.set_shader_parameter(&"gust_from", from)
	_mat.set_shader_parameter(&"gust_to", to)

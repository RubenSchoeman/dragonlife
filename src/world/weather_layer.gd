class_name WeatherLayer
extends Node3D
## Draws the weather round the camera (client only): the overcast deck, the
## rain, the greyer sky and dimmer sun, wet ground, weaker cloud shadows. It
## reads World.weather (the same on every peer). Above the deck the sun
## shines and nothing falls. See docs/design/clouds.md, "Weather".

const DECK_SHADER := preload("res://src/world/shaders/cloud_deck.gdshader")
const RAIN_SHADER := preload("res://src/world/shaders/rain.gdshader")
## The deck's flat middle (m above sea level), thickness and lumps (m).
const DECK_BASE := 700.0
const DECK_THICKNESS := 260.0
const DECK_LUMP := 90.0
## Deck grid: cells of DECK_CELL m, DECK_CELLS a side (reaches past the fade).
const DECK_CELL := 200.0
const DECK_CELLS := 64
const RAIN_BOX := 50.0
const RAIN_STREAKS := 6000
## The weather is looked at this often (s).
const LOOK_EVERY := 0.25
## Seconds for the ground to get wet, and to dry.
const WET_SECONDS := 20.0
const DRY_SECONDS := 150.0

var world: World
## The weather now (looked at every LOOK_EVERY).
var mix := WeatherMix.new()
## How hard the rain falls where the camera is (0..1): the weather's rain,
## none above the deck or in a cave.
var rain_level := 0.0
## How wet the ground looks (0..1).
var wet := 0.0
## 1 under the deck, 0 above it.
var below := 1.0

var _deck := MeshInstance3D.new()
var _rain := MeshInstance3D.new()
var _deck_mat := ShaderMaterial.new()
var _rain_mat := ShaderMaterial.new()
var _since := INF


func _init(p_world: World) -> void:
	world = p_world
	_deck_mat.shader = DECK_SHADER
	_deck_mat.set_shader_parameter(&"thickness", DECK_THICKNESS)
	_deck_mat.set_shader_parameter(&"lump", DECK_LUMP)
	_deck.name = "Deck"
	_deck.mesh = _deck_mesh()
	_deck.material_override = _deck_mat
	_deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_deck.extra_cull_margin = DECK_THICKNESS + DECK_LUMP * 3.0
	_deck.visible = false
	add_child(_deck)
	_rain_mat.shader = RAIN_SHADER
	_rain_mat.set_shader_parameter(&"box", RAIN_BOX)
	_rain.name = "Rain"
	_rain.mesh = _rain_mesh()
	_rain.material_override = _rain_mat
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.custom_aabb = AABB(Vector3.ONE * -100000.0, Vector3.ONE * 200000.0)
	_rain.visible = false
	add_child(_rain)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"weather_wet", 0.0)


func _process(delta: float) -> void:
	var t := Time.get_ticks_usec()
	_do_process(delta)
	PerfStats.since(&"weather", t)


func _do_process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	_since += delta
	if _since >= LOOK_EVERY:
		_since = 0.0
		mix = world.weather.mix_at(world.clock.seconds)
	var sky := world.sky
	below = 1.0 - smoothstep(DECK_BASE, DECK_BASE + DECK_THICKNESS * 0.5 + DECK_LUMP, at.y) * mix.overcast
	sky.weather_sun = lerpf(1.0, mix.sun, below)
	sky.weather_grey = mix.grey * below
	sky.weather_fog = lerpf(1.0, mix.fog, below)
	var clouds := world.cloud_layer
	if clouds != null:
		clouds.shadow_scale = 1.0 - mix.overcast * 0.9
	_update_deck(at, clouds)
	_update_rain(at, delta)


## How deep point `p` is inside the deck (0..1, times its coverage).
func deck_inside(p: Vector3) -> float:
	var lo := DECK_BASE - DECK_THICKNESS * 0.5
	var hi := DECK_BASE + DECK_THICKNESS * 0.5
	var inside := smoothstep(lo - DECK_LUMP, lo, p.y) * (1.0 - smoothstep(hi, hi + DECK_LUMP, p.y))
	return inside * mix.overcast


func deck_visible() -> bool:
	return _deck.visible


func rain_visible() -> bool:
	return _rain.visible


func stats() -> String:
	return "overcast %.2f (deck %s), rain %.2f here (weather %.2f), wet %.2f, %s the deck" % [
			mix.overcast, "on" if _deck.visible else "off", rain_level, mix.rain, wet, "under" if below > 0.5 else "above"]


func _update_deck(at: Vector3, clouds: CloudLayer) -> void:
	_deck.visible = mix.overcast > 0.01
	world.sky.in_deck = deck_inside(at) if _deck.visible else 0.0
	if not _deck.visible:
		return
	_deck.position = Vector3(snappedf(at.x, DECK_CELL), DECK_BASE, snappedf(at.z, DECK_CELL))
	var d := clouds.field.drift(world.clock.seconds) if clouds != null else Vector2.ZERO
	_deck_mat.set_shader_parameter(&"drift", d)
	_deck_mat.set_shader_parameter(&"coverage", mix.overcast)
	if clouds != null:
		clouds.copy_sky_params(_deck_mat)


func _update_rain(at: Vector3, delta: float) -> void:
	var shape := world.shape
	var covered := smoothstep(1.0, 4.0, shape.height_at(at.x, at.z) - at.y)
	var target := mix.rain * below * (1.0 - covered)
	rain_level = move_toward(rain_level, target, delta / 3.0)
	_rain.visible = rain_level > 0.01
	wet = move_toward(wet, mix.rain, delta / (WET_SECONDS if mix.rain > wet else DRY_SECONDS))
	RenderingServer.global_shader_parameter_set(&"weather_wet", wet)
	if not _rain.visible:
		return
	_rain_mat.set_shader_parameter(&"intensity", rain_level)
	var light := lerpf(0.12, 1.0, world.clock.daylight()) * lerpf(1.0, 0.75, mix.grey)
	_rain_mat.set_shader_parameter(&"rain_color", Color(0.72 * light, 0.76 * light, 0.84 * light, 0.3))
	var clouds := world.cloud_layer
	var a := clouds.field.wind_angle() if clouds != null else 0.0
	_rain_mat.set_shader_parameter(&"wind", Vector2.from_angle(a) * 2.5)


## Two grids (underside UV.x = 0, top UV.x = 1) centred on the node.
static func _deck_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var n := DECK_CELLS
	var half := n * DECK_CELL * 0.5
	for layer in 2:
		var first := verts.size()
		for z in n + 1:
			for x in n + 1:
				verts.append(Vector3(x * DECK_CELL - half, 0.0, z * DECK_CELL - half))
				uvs.append(Vector2(float(layer), 0.0))
		for z in n:
			for x in n:
				var a := first + z * (n + 1) + x
				idx.append_array([a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## RAIN_STREAKS quads: each four corners at the same random start in the box.
static func _rain_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in RAIN_STREAKS:
		var p := Vector3(rng.randf(), rng.randf(), rng.randf()) * RAIN_BOX
		var r := Vector2(rng.randf(), rng.randf())
		var first := verts.size()
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			verts.append(p)
			uvs.append(c)
			uv2s.append(r)
		idx.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

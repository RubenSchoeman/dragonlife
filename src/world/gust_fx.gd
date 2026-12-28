class_name GustFx
extends Node3D
## Wing gust feedback: a burst of dust and leaf bits blown along the gust's
## cone at the moment of the downstroke (every machine; drawing only, not
## created on a headless server). A few emitters are reused.
## See docs/design/wing_gust.md, "Look and sound".

const POOL := 4
const PIECES := 70

var _world: World
var _emitters: Array[CPUParticles3D] = []
var _next := 0
## Bursts started (for tests).
var bursts := 0


func _init(p_world: World = null) -> void:
	_world = p_world


func _ready() -> void:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	var bit := BoxMesh.new()
	bit.size = Vector3(0.4, 0.1, 0.3)
	bit.material = material
	for i in POOL:
		var e := CPUParticles3D.new()
		e.name = "Gust%d" % i
		e.mesh = bit
		e.amount = PIECES
		e.one_shot = true
		e.emitting = false
		e.explosiveness = 0.8
		e.lifetime = 1.2
		e.local_coords = false
		e.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		e.spread = 22.0
		e.initial_velocity_min = 9.0
		e.initial_velocity_max = 18.0
		e.damping_min = 10.0
		e.damping_max = 16.0
		e.gravity = Vector3(0.0, -2.0, 0.0)
		e.angular_velocity_min = -540.0
		e.angular_velocity_max = 540.0
		e.scale_amount_min = 0.6
		e.scale_amount_max = 1.6
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(e)
		_emitters.append(e)


## A gust from `chest` along `dir` (GustRules.axis) reaching `reach` metres.
func burst(chest: Vector3, dir: Vector3, reach: float) -> void:
	var e := _emitters[_next]
	_next = (_next + 1) % _emitters.size()
	bursts += 1
	var start := chest + dir * minf(reach * 0.2, 2.0)
	var color := Color(0.62, 0.55, 0.42)
	var biome := _world.biome_at(start.x, start.z) if _world != null else null
	if biome != null:
		color = biome.ground_color.lerp(Color(0.75, 0.7, 0.55), 0.5)
	e.color = color
	e.emission_sphere_radius = clampf(reach * 0.12, 0.4, 1.5)
	e.direction = dir
	e.initial_velocity_max = maxf(reach * 2.0, 6.0)
	e.initial_velocity_min = e.initial_velocity_max * 0.5
	e.global_position = start
	e.restart()

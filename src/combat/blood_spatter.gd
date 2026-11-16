class_name BloodSpatter
extends Node3D
## Hit feedback: a burst of small red pixels scattering from a body that
## was hurt (BloodRules sizes it). Drawing only; not created on a headless
## server. A few emitters are reused.

const POOL := 8
const PIXEL := 0.14
const LIFETIME := 0.9

var _emitters: Array[CPUParticles3D] = []
var _next := 0


func _ready() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * PIXEL
	quad.material = material
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.45, 0.02, 0.03))
	ramp.set_color(1, Color(0.85, 0.08, 0.06))
	for i in POOL:
		var e := CPUParticles3D.new()
		e.name = "Burst%d" % i
		e.mesh = quad
		e.amount = BloodRules.MAX_PIECES
		e.one_shot = true
		e.emitting = false
		e.explosiveness = 0.95
		e.lifetime = LIFETIME
		e.local_coords = false
		e.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		e.direction = Vector3.UP
		e.spread = 110.0
		e.gravity = Vector3(0.0, -14.0, 0.0)
		e.scale_amount_min = 0.7
		e.scale_amount_max = 1.6
		e.color_initial_ramp = ramp
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(e)
		_emitters.append(e)


## A burst at `at` (the body's centre) for `lost` health from a body of `size`.
func burst(at: Vector3, lost: float, size: float) -> void:
	var n := BloodRules.pieces(lost, size)
	if n <= 0:
		return
	var e := _emitters[_next]
	_next = (_next + 1) % _emitters.size()
	e.amount = n
	var v := BloodRules.speed(size)
	e.initial_velocity_min = v.x
	e.initial_velocity_max = v.y
	e.emission_sphere_radius = 0.35 * clampf(size, 0.3, 2.0)
	e.global_position = at
	e.restart()


## Bursts still flying (for tests).
func active_count() -> int:
	var n := 0
	for e in _emitters:
		if e.emitting:
			n += 1
	return n

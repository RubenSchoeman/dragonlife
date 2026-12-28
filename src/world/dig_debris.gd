class_name DigDebris
extends Node3D
## Dig feedback: a burst of small earth or rock cubes out of every fresh
## hole (live edits only, not ones replayed from a log or save). Drawing
## only; not created on a headless server. A few emitters are reused.

const POOL := 6
const PIECES := 28
## A hole deeper than this below the surface throws rock, not soil.
const ROCK_DEPTH := 3.0

var _world: World
var _emitters: Array[CPUParticles3D] = []
var _next := 0


func _init(p_world: World = null) -> void:
	_world = p_world


func _ready() -> void:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 0.3
	cube.material = material
	for i in POOL:
		var e := CPUParticles3D.new()
		e.name = "Burst%d" % i
		e.mesh = cube
		e.amount = PIECES
		e.one_shot = true
		e.emitting = false
		e.explosiveness = 0.85
		e.lifetime = 1.4
		e.local_coords = false
		e.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		e.direction = Vector3.UP
		e.spread = 55.0
		e.initial_velocity_min = 3.0
		e.initial_velocity_max = 8.0
		e.gravity = Vector3(0.0, -18.0, 0.0)
		e.angular_velocity_min = -360.0
		e.angular_velocity_max = 360.0
		e.scale_amount_min = 0.5
		e.scale_amount_max = 1.4
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(e)
		_emitters.append(e)
	_world.edits.applied.connect(_on_applied)


func _on_applied(_index: int, op: DigOp, live: bool) -> void:
	if not live:
		return
	if op.kind == DigOp.Kind.LEVEL:
		# Dirt thrown up off the levelled floor, not from over it.
		burst(op.center + Vector3.UP * (0.4 - op.radius * 0.7), op.radius)
	else:
		burst(op.center, op.radius)


func burst(center: Vector3, radius: float) -> void:
	var e := _emitters[_next]
	_next = (_next + 1) % _emitters.size()
	var biome := _world.biome_at(center.x, center.z)
	var deep := center.y < _world.shape.height_at(center.x, center.z) - ROCK_DEPTH
	var color := Color(0.45, 0.35, 0.25)
	if biome != null:
		color = (biome.cliff_color if deep else biome.ground_color.lerp(Color(0.62, 0.48, 0.33), 0.6)).lightened(0.15)
	e.color = color
	# From the top of the hole, so the pieces are not hidden inside the rock.
	e.emission_sphere_radius = radius * 0.4
	e.global_position = center + Vector3.UP * radius * 0.7
	e.restart()


## Bursts still flying (for tests).
func active_count() -> int:
	var n := 0
	for e in _emitters:
		if e.emitting:
			n += 1
	return n

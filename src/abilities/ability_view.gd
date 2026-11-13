class_name AbilityView
extends Node3D
## Draws abilities (client only): breath as a stream of flat billboard puffs
## from each breathing dragon's mouth, shots as small rocks, a dust burst
## where a shot lands and a grey "fizzle" puff when the owner's bar is too
## empty. All puffs share one MultiMesh (one draw call); they are simulated
## here on the CPU, nothing on the GPU, nothing on a server.
## See docs/design/abilities.md.

const MAX_PUFFS := 600
## Seconds a breath puff lives: it travels the ability's reach in this time.
const BREATH_LIFE := 0.55
## Breath puffs started per second per dragon.
const BREATH_RATE := 70.0
const SMOKE := Color(0.25, 0.23, 0.22)

var session: Session
var abilities: AbilityService

var _multimesh: MultiMesh
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _age := PackedFloat32Array()
var _life := PackedFloat32Array()
var _size0 := PackedFloat32Array()
var _size1 := PackedFloat32Array()
var _color := PackedColorArray()
var _fade := PackedColorArray()
## dragon net id -> puffs owed (fractions carry to the next frame)
var _owed := {}
## projectile id -> MeshInstance3D
var _rocks := {}
var _fizzles_seen := 0
var _rng := RandomNumberGenerator.new()


func _init(p_session: Session = null, p_abilities: AbilityService = null) -> void:
	session = p_session
	abilities = p_abilities


func _ready() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.use_colors = true
	_multimesh.mesh = _hexagon(mat)
	_multimesh.instance_count = MAX_PUFFS
	_multimesh.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Puffs"
	mmi.multimesh = _multimesh
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Puffs are placed in world space every frame.
	mmi.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	add_child(mmi)


func _process(delta: float) -> void:
	for d: Dragon in session.dragons.values():
		_emit_breath(d, delta)
	_check_fizzle()
	_update_rocks()
	_step_puffs(delta)


## Where the breath leaves the drawn head, and where it goes.
static func mouth_of(d: Dragon) -> Vector3:
	var model := d.model
	if model == null or not model.is_inside_tree():
		return AbilityRules.mouth(d.def, d.global_position, d.motion.yaw)
	var head := model.rig.index(&"head")
	var pose := model.skeleton.global_transform * model.skeleton.get_bone_global_pose(head)
	return pose * (model.rig.points[&"head_tip"] - model.rig.position_of(&"head"))


func _emit_breath(d: Dragon, delta: float) -> void:
	var ab := d.ability
	if ab == null or not ab.is_breath() or not d.breathing or d.is_dead():
		_owed.erase(d.net_id)
		return
	var owed: float = _owed.get(d.net_id, 0.0) + BREATH_RATE * delta
	var count := int(owed)
	_owed[d.net_id] = owed - count
	if count == 0:
		return
	var origin := mouth_of(d)
	var dir := AbilityRules.aim(d.motion.yaw, d.input.look_yaw, d.input.look_pitch)
	var speed := ab.reach / BREATH_LIFE
	# Puffs grow to about the width of the cone's outer half at the end.
	var end_size := ab.particle_size + ab.reach * tan(ab.cone_angle) * 0.7
	for i in count:
		var spread := _random_in_cone(dir, ab.cone_angle * 0.8)
		var start := origin + spread * _rng.randf() * speed * delta
		_add(start, spread * speed * _rng.randf_range(0.8, 1.05) + d.motion.velocity, BREATH_LIFE * _rng.randf_range(0.85, 1.1),
				ab.particle_size, end_size, ab.color, ab.color.lerp(SMOKE, 0.6) if ab.effect == &"burn" else ab.color)


## The owner pressed the key with too little in the bar: a grey puff.
func _check_fizzle() -> void:
	var d := session.local_dragon
	if d == null or d.fizzles == _fizzles_seen:
		return
	_fizzles_seen = d.fizzles
	var origin := mouth_of(d)
	for i in 10:
		var v := _random_in_cone(Vector3.UP, 1.2) * 1.5
		_add(origin, v, 0.6, 0.2, 0.6, Color(0.6, 0.6, 0.6, 0.8), Color(0.5, 0.5, 0.5, 0.0))


func _update_rocks() -> void:
	for id: int in abilities.projectiles:
		var p: Projectile = abilities.projectiles[id]
		var rock: MeshInstance3D = _rocks.get(id)
		if rock == null:
			rock = _make_rock(p.ability)
			_rocks[id] = rock
			add_child(rock)
		rock.position = p.position
		rock.rotation += Vector3(0.21, 0.13, 0.0)


## A shot landed or ended (called by AbilityService).
func projectile_ended(p: Projectile) -> void:
	var rock: MeshInstance3D = _rocks.get(p.id)
	if rock != null:
		rock.queue_free()
		_rocks.erase(p.id)
	if p.landed:
		var dust := p.ability.color.lightened(0.25)
		for i in 16:
			_add(p.position, _random_in_cone(Vector3.UP, 1.3) * _rng.randf_range(2.0, 6.0), 0.8,
					0.4, 1.4, dust, Color(dust, 0.0))


func _make_rock(ab: AbilityDef) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = ab.particle_size
	mesh.height = ab.particle_size * 1.7
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = ab.color
	mat.roughness = 1.0
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	return mi


func _add(pos: Vector3, vel: Vector3, life: float, size0: float, size1: float, color: Color, fade: Color) -> void:
	if _pos.size() >= MAX_PUFFS:
		return
	_pos.append(pos)
	_vel.append(vel)
	_age.append(0.0)
	_life.append(life)
	_size0.append(size0)
	_size1.append(size1)
	_color.append(color)
	_fade.append(fade)


func _step_puffs(delta: float) -> void:
	var i := 0
	while i < _pos.size():
		_age[i] += delta
		if _age[i] >= _life[i]:
			_remove(i)
			continue
		_pos[i] += _vel[i] * delta
		i += 1
	var n := _pos.size()
	_multimesh.visible_instance_count = n
	for k in n:
		var t := _age[k] / _life[k]
		var s := lerpf(_size0[k], _size1[k], t)
		_multimesh.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * s), _pos[k]))
		var c := _color[k].lerp(_fade[k], t)
		c.a *= 1.0 - t * t
		_multimesh.set_instance_color(k, c)


## Swap-removes puff `i` (order does not matter).
func _remove(i: int) -> void:
	var last := _pos.size() - 1
	_pos[i] = _pos[last]
	_vel[i] = _vel[last]
	_age[i] = _age[last]
	_life[i] = _life[last]
	_size0[i] = _size0[last]
	_size1[i] = _size1[last]
	_color[i] = _color[last]
	_fade[i] = _fade[last]
	_pos.resize(last)
	_vel.resize(last)
	_age.resize(last)
	_life.resize(last)
	_size0.resize(last)
	_size1.resize(last)
	_color.resize(last)
	_fade.resize(last)


## A flat hexagon one metre across (a rounder puff than a square).
static func _hexagon(mat: Material) -> ArrayMesh:
	var verts := PackedVector3Array()
	for i in 6:
		var a := TAU * i / 6.0
		var b := TAU * (i + 1) / 6.0
		verts.append_array([Vector3.ZERO, Vector3(cos(b), sin(b), 0.0) * 0.5, Vector3(cos(a), sin(a), 0.0) * 0.5])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)
	return mesh


## A random unit direction within `angle` (rad) of `dir`.
func _random_in_cone(dir: Vector3, angle: float) -> Vector3:
	var side := dir.cross(Vector3.UP)
	if side.length_squared() < 0.01:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized()
	var a := _rng.randf() * angle
	return dir.rotated(side, a).rotated(dir, _rng.randf() * TAU).normalized()

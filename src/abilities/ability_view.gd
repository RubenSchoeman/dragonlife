class_name AbilityView
extends Node3D
## Draws abilities (client only): breath as a stream of flat billboard puffs
## from each breathing dragon's mouth, shots as small rocks or arrows
## (pointing along their flight; one mesh per ability, shared), a dust burst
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
## ability id -> its shot's Mesh (shared by every shot of it)
var _meshes := {}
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
			rock = MeshInstance3D.new()
			rock.mesh = _shot_mesh(p.ability)
			_rocks[id] = rock
			add_child(rock)
		if p.ability.shape != &"rock":
			rock.basis = arrow_basis(p.velocity)
			rock.position = p.position
		else:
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
		# An arrow kicks up a little; a rock or a stone a cloud.
		var small := p.ability.shape != &"rock"
		for i in 4 if small else 16:
			_add(p.position, _random_in_cone(Vector3.UP, 1.3) * _rng.randf_range(2.0, 6.0) * (0.4 if small else 1.0), 0.8,
					0.1 if small else 0.4, 0.4 if small else 1.4, dust, Color(dust, 0.0))


## The mesh of `ab`'s shots, made once.
func _shot_mesh(ab: AbilityDef) -> Mesh:
	var mesh: Mesh = _meshes.get(ab.id)
	if mesh == null:
		match ab.shape:
			&"arrow":
				mesh = arrow_mesh(ab)
			&"spike":
				mesh = spike_mesh(ab)
			_:
				mesh = _rock_mesh(ab)
		_meshes[ab.id] = mesh
	return mesh


static func _rock_mesh(ab: AbilityDef) -> Mesh:
	var mesh := SphereMesh.new()
	mesh.radius = ab.particle_size
	mesh.height = ab.particle_size * 1.7
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = ab.color
	mat.roughness = 1.0
	mesh.material = mat
	return mesh


## An arrow along −z (its point forward), `particle_size` × 10 long:
## a square shaft in the ability's colour, an iron head and three pale
## fletching vanes at the back. Flat-shaded, vertex-coloured.
static func arrow_mesh(ab: AbilityDef) -> ArrayMesh:
	var length := ab.particle_size * 10.0
	var w := maxf(ab.particle_size * 0.18, 0.008)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var back := length * 0.5
	var tip := -length * 0.5
	var head_len := length * 0.1
	# Shaft.
	_box(st, Vector3(-w, -w, tip + head_len), Vector3(w, w, back), ab.color)
	# Head: a flat four-sided point.
	var iron := Color(0.32, 0.33, 0.36)
	var hw := w * 3.0
	var base_z := tip + head_len
	var ring := [Vector3(-hw, 0, base_z), Vector3(0, hw * 0.5, base_z), Vector3(hw, 0, base_z), Vector3(0, -hw * 0.5, base_z)]
	var point := Vector3(0, 0, tip)
	for i in 4:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 4]
		_tri(st, point, b, a, iron)
		_tri(st, a, b, Vector3(0, 0, base_z), iron)
	# Fletching: three thin vanes, both sides drawn.
	var feather := Color(0.88, 0.86, 0.8)
	var f0 := back - length * 0.22
	for i in 3:
		var ang := TAU * i / 3.0
		var out := Vector3(cos(ang), sin(ang), 0.0) * w * 5.0
		var a := Vector3(0, 0, f0)
		var b := Vector3(0, 0, back)
		var c := out + Vector3(0, 0, back - length * 0.03)
		_tri(st, a, b, c, feather)
		_tri(st, a, c, b, feather)
	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	# Tiny and thin: both sides drawn, whatever the winding.
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	return mesh


## A spike along −z (its point forward), `particle_size` × 8 long: a bare
## five-sided quill in the ability's colour, dark at the root.
static func spike_mesh(ab: AbilityDef) -> ArrayMesh:
	var length := ab.particle_size * 8.0
	var w := ab.particle_size * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var root := ab.color.darkened(0.55)
	var back := Vector3(0, 0, length * 0.5)
	var point := Vector3(0, 0, -length * 0.5)
	for i in 5:
		var a0 := TAU * i / 5.0
		var a1 := TAU * (i + 1) / 5.0
		var p0 := Vector3(cos(a0) * w, sin(a0) * w, length * 0.3)
		var p1 := Vector3(cos(a1) * w, sin(a1) * w, length * 0.3)
		_tri(st, point, p1, p0, ab.color.darkened(0.08 * (i % 2)))
		_tri(st, back, p0, p1, root)
	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.7
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	return mesh


## A basis that points an arrow (along −z) along `velocity`.
static func arrow_basis(velocity: Vector3) -> Basis:
	if velocity.length_squared() < 1e-6:
		return Basis.IDENTITY
	var dir := velocity.normalized()
	var up := Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
	return Basis.looking_at(dir, up)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	st.set_smooth_group(0xFFFFFFFF)  # flat shading
	st.set_color(color)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


static func _box(st: SurfaceTool, lo: Vector3, hi: Vector3, color: Color) -> void:
	var p := [Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(lo.x, hi.y, lo.z),
			Vector3(lo.x, lo.y, hi.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)]
	for f: Array in [[0, 3, 2, 1], [4, 5, 6, 7], [0, 1, 5, 4], [3, 7, 6, 2], [0, 4, 7, 3], [1, 2, 6, 5]]:
		_tri(st, p[f[0]], p[f[1]], p[f[2]], color)
		_tri(st, p[f[0]], p[f[2]], p[f[3]], color)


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

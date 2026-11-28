class_name PatchView
extends Node3D
## Draws the ground patches (client): one MultiMesh per look (PatchDef.LOOKS):
## discs tilted to the ground (frost, mud, …), ice discs on the water, and
## cloud puffs. Each instance carries its start and end so the shader fades
## it in and out; a frame costs one uniform per material and the buffers
## are rebuilt only when the patch list changes. See docs/design/kin.md,
## "Part b".

const SHADER := """
shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_opaque;
uniform float now;
uniform float puff = 0.0;
varying float v_alpha;
varying float v_glow;
void vertex() {
	float start = INSTANCE_CUSTOM.x;
	float end = INSTANCE_CUSTOM.y;
	float grow = smoothstep(start, start + 0.6, now) * (1.0 - smoothstep(end - 2.0, end, now));
	if (puff > 0.5) {
		float t = now * 0.4 + INSTANCE_CUSTOM.z;
		VERTEX *= 0.85 + 0.15 * sin(t * 2.0);
		VERTEX.y += sin(t) * 0.3;
	}
	VERTEX.xz *= 0.6 + 0.4 * grow;
	v_alpha = grow;
	v_glow = INSTANCE_CUSTOM.w;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.35 + 0.6 * (1.0 - COLOR.a);
	EMISSION = COLOR.rgb * v_glow * v_alpha;
	ALPHA = COLOR.a * v_alpha;
}
"""

## Discs are raised this much over their foot so they do not flicker in
## the ground (m); ice a little more, over the sea's ripples.
const LIFT := 0.07
const ICE_LIFT := 0.12
## Puffs per cloud patch, shards per crystal patch.
const PUFFS := 4
const SHARDS := 7

var session: Session
## Instances drawn per look, for tests.
var counts := {}
var _layers := {}  # look -> MultiMeshInstance3D
var _materials: Array[ShaderMaterial] = []


func _init(p_session: Session = null) -> void:
	session = p_session


func _ready() -> void:
	_layers[&"disc"] = _layer(_disc_mesh(), false)
	_layers[&"ice"] = _layer(_disc_mesh(), false, true)
	var sphere := SphereMesh.new()
	sphere.radial_segments = 8
	sphere.rings = 4
	_layers[&"cloud"] = _layer(sphere, true)
	_layers[&"shards"] = _layer(_shard_mesh(), false, true)


func _process(_delta: float) -> void:
	var now := session.server_seconds() if session != null else 0.0
	for m in _materials:
		m.set_shader_parameter("now", now)


## Redraws every patch of `field` (on this machine's clock `now`).
func set_state(field: PatchField, _now: float) -> void:
	var by_look := {&"disc": [], &"ice": [], &"cloud": [], &"shards": []}
	for s: PatchSpot in field.patches.values():
		var list: Array = by_look.get(s.def.look, by_look[&"disc"])
		list.append(s)
	for look: StringName in by_look:
		_fill(look, by_look[look])


func _fill(look: StringName, spots: Array) -> void:
	var inst: MultiMeshInstance3D = _layers.get(look)
	if inst == null:
		return
	var mm := inst.multimesh
	var per := PUFFS if look == &"cloud" else SHARDS if look == &"shards" else 1
	mm.instance_count = spots.size() * per
	var i := 0
	for s: PatchSpot in spots:
		var custom := Color(s.started, s.ends, float(s.id % 97) * 0.37, s.def.glow)
		var r := s.def.radius
		if look == &"shards":
			i = _fill_shards(mm, i, s, custom)
			continue
		if look == &"cloud":
			for k in PUFFS:
				var a := TAU * (float(k) / PUFFS) + float(s.id)
				var off := Vector3(cos(a), 0.0, sin(a)) * r * 0.45 + Vector3.UP * s.def.height * (0.35 + 0.15 * (k % 2))
				var size := r * (0.55 + 0.1 * float((s.id + k) % 3))
				mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(size, size * 0.7, size)), s.position + off))
				mm.set_instance_color(i, s.def.color)
				mm.set_instance_custom_data(i, custom)
				i += 1
			continue
		var basis := Basis.IDENTITY
		if look == &"disc":
			basis = _ground_basis(s.position, r)
		var lift := ICE_LIFT if look == &"ice" else LIFT
		mm.set_instance_transform(i, Transform3D(basis.scaled(Vector3(r, 1.0, r)), s.position + basis.y * lift))
		mm.set_instance_color(i, s.def.color)
		mm.set_instance_custom_data(i, custom)
		i += 1
	counts[look] = mm.instance_count


## Shards standing round a crystal patch: spikes of a few sizes, leaning
## out, on the ground under each. Returns the next instance.
func _fill_shards(mm: MultiMesh, i: int, s: PatchSpot, custom: Color) -> int:
	var world := session.world if session != null else null
	var r := s.def.radius
	for k in SHARDS:
		var h := float(s.id * 13 + k * 7)
		var a := TAU * float(k) / SHARDS + fmod(h * 0.618, 1.0)
		var d := r * (0.15 + 0.8 * fmod(h * 0.377, 1.0))
		var at := s.position + Vector3(cos(a) * d, 0.0, sin(a) * d)
		if world != null and not s.on_water:
			at.y = world.shape.height_at(at.x, at.z)
		var size := 0.35 + 0.45 * fmod(h * 0.211, 1.0)
		var lean := Basis(Vector3(sin(a), 0.0, -cos(a)), 0.25 + 0.35 * fmod(h * 0.5, 1.0))
		var basis := lean * Basis(Vector3.UP, a)
		mm.set_instance_transform(i, Transform3D(basis.scaled(Vector3(size, size * 2.2, size)), at - Vector3.UP * 0.1))
		mm.set_instance_color(i, s.def.color)
		mm.set_instance_custom_data(i, custom)
		i += 1
	return i


## A basis whose up is the ground's normal round `at` (from the terrain
## shape; a flat basis without a world).
func _ground_basis(at: Vector3, r: float) -> Basis:
	var world := session.world if session != null else null
	if world == null:
		return Basis.IDENTITY
	var shape := world.shape
	var e := maxf(r * 0.7, 1.0)
	var dx := shape.height_at(at.x + e, at.z) - shape.height_at(at.x - e, at.z)
	var dz := shape.height_at(at.x, at.z + e) - shape.height_at(at.x, at.z - e)
	var up := Vector3(-dx, 2.0 * e, -dz).normalized()
	var x := up.cross(Vector3.BACK).normalized()
	if x.length_squared() < 0.01:
		return Basis.IDENTITY
	var z := x.cross(up).normalized()
	return Basis(x, up, z)


## `solid`: drawn opaque (ice: the sea's transparent surface would hide a
## transparent disc); it still grows and shrinks.
func _layer(mesh: Mesh, puff: bool, solid := false) -> MultiMeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = SHADER.replace("ALPHA = COLOR.a * v_alpha;", "") if solid else SHADER
	mat.set_shader_parameter("puff", 1.0 if puff else 0.0)
	_materials.append(mat)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Patches are spread over the world: never cull the whole set.
	inst.custom_aabb = AABB(Vector3(-1e5, -1e3, -1e5), Vector3(2e5, 2e3, 2e5))
	add_child(inst)
	return inst


## A crystal spike: a four-sided point 1 high, 0.35 across, flat-shaded.
static func _shard_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tip := Vector3.UP
	var base: Array[Vector3] = [Vector3(0.18, 0, 0), Vector3(0, 0, 0.18), Vector3(-0.18, 0, 0), Vector3(0, 0, -0.18)]
	for k in 4:
		var a := base[k]
		var b := base[(k + 1) % 4]
		st.set_normal((b - a).cross(tip - a).normalized())
		st.add_vertex(a)
		st.add_vertex(tip)
		st.add_vertex(b)
	return st.commit()


## A flat disc of radius 1 facing up (a fan of 16 triangles).
static func _disc_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 16
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(cos(a1), 0.0, sin(a1)))
		st.add_vertex(Vector3(cos(a0), 0.0, sin(a0)))
	return st.commit()

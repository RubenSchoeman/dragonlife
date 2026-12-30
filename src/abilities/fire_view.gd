class_name FireView
extends Node3D
## Draws the wildfires (client): every flame in one MultiMesh, the smoke over
## burning trees in another, and the charred wood each kind of tree leaves
## (FloraMeshes.build_charred) in one per kind. Flames flicker, grow and die down in their shader (each instance
## carries its start and end time), so a frame costs one uniform; the
## buffers are rebuilt only when the server's fire list changes. Burnt plants
## are hidden in the FloraLayer. When it is dark, a small pool of shadowless
## lights (FireLightRules) lights the fires nearest the camera; fires close
## together share one. See docs/design/abilities.md, "Wildfire".

const FLAME_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float now;
varying float v_fade;
void vertex() {
	float start = INSTANCE_CUSTOM.x;
	float end = INSTANCE_CUSTOM.y;
	float phase = INSTANCE_CUSTOM.z;
	float grow = smoothstep(start, start + 1.5, now) * (1.0 - smoothstep(end - 2.5, end, now));
	float flick = 1.0 + 0.22 * sin(now * 9.0 + phase) + 0.1 * sin(now * 23.0 + phase * 3.1);
	VERTEX.y *= flick;
	VERTEX.xz *= 1.0 + 0.12 * sin(now * 7.0 + phase * 1.7);
	VERTEX.x += sin(now * 4.0 + phase) * 0.12 * VERTEX.y;
	VERTEX *= grow;
	v_fade = grow;
}
void fragment() {
	ALBEDO = COLOR.rgb * (0.8 + 0.4 * v_fade);
}
"""

const SMOKE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, depth_draw_never;
uniform float now;
varying float v_alpha;
void vertex() {
	float start = INSTANCE_CUSTOM.x;
	float end = INSTANCE_CUSTOM.y;
	float t = fract(now * 0.2 + INSTANCE_CUSTOM.z);
	float grow = smoothstep(start, start + 3.0, now) * (1.0 - smoothstep(end - 4.0, end, now));
	VERTEX *= 0.6 + 1.8 * t;
	VERTEX.y += t * 7.0;
	VERTEX.x += t * t * 2.0;
	v_alpha = (1.0 - t) * 0.45 * grow;
}
void fragment() {
	ALBEDO = vec3(0.16, 0.15, 0.14);
	ALPHA = v_alpha;
}
"""

const FLAME_COLORS: Array[Color] = [Color(1.0, 0.85, 0.3), Color(1.0, 0.5, 0.1), Color(0.85, 0.18, 0.05)]

var session: Session
## The fires drawn: id -> FireSpot with `started`/`ends` in this view's clock.
var fires := {}
## Feet of the burnt plants drawn as charred trunks or hidden.
var burnt_feet := PackedVector3Array()
var _clock := 0.0
var _flames: MultiMeshInstance3D
var _smoke: MultiMeshInstance3D
## Felled trees: logs, one mesh for all kinds.
var _logs: MultiMeshInstance3D
var _char_material: StandardMaterial3D
## Charred trees standing: flora id -> MultiMeshInstance3D (made when the
## first of its kind burns down).
var _char := {}
## Burnt trees' feet -> which way they stood (rad).
var _char_yaw := {}
var _flame_material: ShaderMaterial
var _smoke_material: ShaderMaterial
var _lights: Array[OmniLight3D] = []
## Per light: weight (0: off) and flicker phase.
var _light_weight: Array[float] = []
var _since_pick := INF
var _lights_dirty := true
## Darkness used for the lights (0 day .. 1 night); tests may set it.
var darkness_override := -1.0
## The charred ground (terrain and grass shaders read it).
var scorch := ScorchMap.new()


func _init(p_session: Session = null) -> void:
	session = p_session


func _ready() -> void:
	_flame_material = ShaderMaterial.new()
	_flame_material.shader = Shader.new()
	_flame_material.shader.code = FLAME_SHADER
	_smoke_material = ShaderMaterial.new()
	_smoke_material.shader = Shader.new()
	_smoke_material.shader.code = SMOKE_SHADER
	_flames = _layer(_flame_mesh(), _flame_material, true)
	_smoke = _layer(_puff_mesh(), _smoke_material, true)
	_char_material = StandardMaterial3D.new()
	_char_material.vertex_color_use_as_albedo = true
	_char_material.roughness = 1.0
	_char_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_logs = _layer(_trunk_mesh(), _char_material, false)
	_logs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for i in FireLightRules.MAX_LIGHTS:
		var light := OmniLight3D.new()
		light.light_color = FireLightRules.COLOR
		light.shadow_enabled = false
		light.omni_attenuation = 1.4
		light.visible = false
		add_child(light)
		_lights.append(light)
		_light_weight.append(0.0)


func _process(delta: float) -> void:
	_clock += delta
	var cam := get_viewport().get_camera_3d()
	var world := session.world if session != null else null
	if cam != null and world != null:
		scorch.update(cam.global_position, world.clock.seconds)
	_flame_material.set_shader_parameter("now", _clock)
	_smoke_material.set_shader_parameter("now", _clock)
	_update_lights(delta)


## Fire lights shining right now (for tests).
func light_count() -> int:
	var n := 0
	for l in _lights:
		if l.visible:
			n += 1
	return n


func _darkness() -> float:
	if darkness_override >= 0.0:
		return darkness_override
	var world := session.world if session != null else null
	return 1.0 - world.clock.daylight() if world != null else 0.0


## Re-picks the lit clusters 4 times a second (or when the fires change) and
## flickers the lights every frame.
func _update_lights(delta: float) -> void:
	var dark := _darkness()
	if dark < FireLightRules.MIN_DARKNESS or fires.is_empty():
		if _light_weight[0] > 0.0 or _lights[0].visible:
			for i in _lights.size():
				_lights[i].visible = false
				_light_weight[i] = 0.0
		_lights_dirty = true
		return
	_since_pick += delta
	if _lights_dirty or _since_pick >= 0.25:
		_since_pick = 0.0
		_lights_dirty = false
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		var eye := cam.global_position if cam != null else Vector3.ZERO
		var lit: Array = []
		for s: FireSpot in fires.values():
			if _clock >= s.started and _clock < s.ends:
				lit.append(s)
		var picks := FireLightRules.pick(lit, eye)
		for i in _lights.size():
			var on := i < picks.size()
			_light_weight[i] = picks[i].w if on else 0.0
			_lights[i].visible = on
			if on:
				_lights[i].position = Vector3(picks[i].x, picks[i].y, picks[i].z)
				_lights[i].omni_range = FireLightRules.light_range(picks[i].w)
	for i in _lights.size():
		if _light_weight[i] <= 0.0:
			continue
		var flick := 1.0 + 0.15 * sin(_clock * 11.0 + i * 1.7) + 0.08 * sin(_clock * 27.0 + i * 3.1)
		_lights[i].light_energy = FireLightRules.energy(_light_weight[i], dark) * flick


## The server's fire list: FireSpot records (FireSpot.to_record) and the
## burnt plants ([foot, scale, flora id]).
func set_state(records: Array, burnt: Array) -> void:
	var seen := {}
	for r: Variant in records:
		var s := FireSpot.from_record(r) if r is Array else null
		if s == null:
			continue
		seen[s.id] = true
		var old: FireSpot = fires.get(s.id)
		# Keep the start a fire already had here (its flames do not regrow).
		s.started = old.started if old != null else _clock + s.started
		s.ends = _clock + s.ends
		fires[s.id] = s
	for id: int in fires.keys():
		if not seen.has(id):
			fires.erase(id)
	_rebuild_flames()
	_lights_dirty = true
	var feet := PackedVector3Array()
	var trunks: Array = []
	for b: Variant in burnt:
		if not b is Array or (b as Array).size() < 3:
			continue
		feet.append(b[0])
		var def := ContentRegistry.get_def("flora", StringName(b[2])) as FloraDef
		if def != null and def.climbable:
			trunks.append([b[0], float(b[1]), def, (b as Array).size() > 3 and bool(b[3])])
	if feet != burnt_feet:
		burnt_feet = feet
		_rebuild_char(trunks)
		var world := session.world if session != null else null
		if world != null and world.flora_layer != null:
			world.flora_layer.set_burnt(feet)


## Flames drawn right now (for tests).
## The charred ground from the server: x, z, radius, game seconds it burnt
## (four floats each), and game seconds a scar lasts.
func set_scars(records: PackedFloat32Array, life: float) -> void:
	scorch.set_scars(records, life)


func flame_count() -> int:
	return _flames.multimesh.instance_count if _flames != null else 0


## Charred trees and felled logs drawn right now (for tests).
func char_count() -> int:
	var n := _logs.multimesh.instance_count if _logs != null else 0
	for id: StringName in _char:
		n += charred_of(id)
	return n


## Charred trees of kind `id` drawn standing right now (for tests).
func charred_of(id: StringName) -> int:
	return (_char[id] as MultiMeshInstance3D).multimesh.instance_count if _char.has(id) else 0


func _rebuild_flames() -> void:
	var flames := PackedFloat32Array()
	var smoke := PackedFloat32Array()
	var n := 0
	var puffs := 0
	for s: FireSpot in fires.values():
		for f in FireRules.flames(s):
			var phase := float((s.id * 7 + n) % 13) * 0.9
			_append(flames, s.position + Vector3(f.x, f.y, f.z), f.w, s.started, s.ends, phase, FLAME_COLORS[n % 3])
			n += 1
		if s.is_plant() and s.height > 3.0 * s.scale:
			for i in 3:
				_append(smoke, s.position + Vector3(0.0, s.height, 0.0), s.scale, s.started, s.ends, i / 3.0, Color.WHITE)
				puffs += 1
	_fill(_flames.multimesh, flames, n)
	_fill(_smoke.multimesh, smoke, puffs)


func _rebuild_char(trunks: Array) -> void:
	var layer: FloraLayer = session.world.flora_layer if session != null and session.world != null else null
	var logs := PackedFloat32Array()
	var by_kind := {}  # flora id -> instance buffer
	var yaws := {}
	for t: Array in trunks:
		var foot: Vector3 = t[0]
		var scale: float = t[1]
		var def: FloraDef = t[2]
		var a := foot.x * 1.7 + foot.z * 0.9  # a fixed twist per trunk
		if t[3]:
			_append_log(logs, foot, scale, def.trunk_height * scale * 0.85, a)
			continue
		# As the tree stood (still drawn now, set_burnt comes after this).
		var yaw: float = _char_yaw.get(foot, NAN)
		if is_nan(yaw) and layer != null:
			yaw = layer.yaw_at(foot)
		if is_nan(yaw):
			yaw = a
		yaws[foot] = yaw
		var c := cos(yaw) * scale
		var sn := sin(yaw) * scale
		var buf: PackedFloat32Array = by_kind.get(def.id, PackedFloat32Array())
		buf.append_array([c, 0.0, sn, foot.x, 0.0, scale, 0.0, foot.y, -sn, 0.0, c, foot.z,
				0.0081, 0.0064, 0.0049, 1.0, 0.0, 0.0, 0.0, 0.0])
		by_kind[def.id] = buf  # packed arrays are copied: put it back
		if not _char.has(def.id):
			var node := _layer(FloraMeshes.build_charred(def), _char_material, false)
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			_char[def.id] = node
	_char_yaw = yaws
	_fill(_logs.multimesh, logs, logs.size() / 20)
	for id: StringName in _char:
		var buf: PackedFloat32Array = by_kind.get(id, PackedFloat32Array())
		_fill((_char[id] as MultiMeshInstance3D).multimesh, buf, buf.size() / 20)


## A knocked-down tree: a bark-brown log from its foot, fallen downhill
## (of four ways round its twist `a`) and lying along the ground.
func _append_log(buf: PackedFloat32Array, foot: Vector3, scale: float, h: float, a: float) -> void:
	var shape: TerrainShape = session.world.shape if session != null and session.world != null else null
	var lift := 0.2 * scale
	var start := foot + Vector3.UP * lift
	var end := foot + Vector3(cos(a), 0.0, sin(a)) * h + Vector3.UP * lift
	if shape != null:
		start.y = shape.height_at(foot.x, foot.z) + lift
		var low := INF
		for i in 4:
			var b := a + PI * 0.5 * i
			var e := foot + Vector3(cos(b), 0.0, sin(b)) * h
			e.y = shape.height_at(e.x, e.z) + lift
			if e.y < low:
				low = e.y
				end = e
	var axis := end - start
	var along := axis.normalized()
	var up := (Vector3.UP - along * along.dot(Vector3.UP)).normalized() * scale
	var side := up.cross(along).normalized() * scale
	# The mesh's up runs along the log, its x is up, its z to the side.
	buf.append_array([up.x, axis.x, side.x, start.x, up.y, axis.y, side.y, start.y, up.z, axis.z, side.z, start.z,
			0.2, 0.12, 0.06, 1.0, 0.0, 0.0, 0.0, 0.0])


## One instance: transform (a uniform `size` scale at `at`), colour, custom
## (start, end, phase).
static func _append(buf: PackedFloat32Array, at: Vector3, size: float, start: float, end: float, phase: float, color: Color) -> void:
	buf.append_array([size, 0.0, 0.0, at.x, 0.0, size, 0.0, at.y, 0.0, 0.0, size, at.z,
			color.r, color.g, color.b, color.a, start, end, phase, 0.0])


static func _fill(mm: MultiMesh, buf: PackedFloat32Array, count: int) -> void:
	mm.instance_count = count
	if count > 0:
		mm.buffer = buf


func _layer(mesh: Mesh, material: Material, custom: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if custom:
		# Flames grow and move in the shader: keep them from being culled early.
		node.extra_cull_margin = 8.0
	add_child(node)
	return node


## A flame: a six-sided spindle 1 m high, yellow at the foot to red at the tip.
static func _flame_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring: Array[Vector3] = []
	for i in 6:
		var a := TAU * i / 6.0
		ring.append(Vector3(cos(a) * 0.32, 0.3, sin(a) * 0.32))
	var foot := Vector3.ZERO
	var tip := Vector3(0.0, 1.0, 0.0)
	for i in 6:
		var a := ring[i]
		var b := ring[(i + 1) % 6]
		st.set_color(Color(1.0, 0.9, 0.45))
		st.add_vertex(foot)
		st.set_color(Color(1.0, 0.75, 0.25))
		st.add_vertex(b)
		st.add_vertex(a)
		st.set_color(Color(1.0, 0.75, 0.25))
		st.add_vertex(a)
		st.add_vertex(b)
		st.set_color(Color(0.9, 0.25, 0.05))
		st.add_vertex(tip)
	return st.commit()


## A smoke puff: a low-poly ball 1 m across.
static func _puff_mesh() -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 6
	sphere.rings = 3
	var st := SurfaceTool.new()
	st.create_from(sphere, 0)
	return st.commit()


## A felled log: a tapered six-sided post 1 m high with a broken top.
static func _trunk_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color.WHITE)  # each trunk's colour is its instance's
	for i in 6:
		var a0 := TAU * i / 6.0
		var a1 := TAU * (i + 1) / 6.0
		var b0 := Vector3(cos(a0) * 0.3, 0.0, sin(a0) * 0.3)
		var b1 := Vector3(cos(a1) * 0.3, 0.0, sin(a1) * 0.3)
		var t0 := Vector3(cos(a0) * 0.12, 1.0 - 0.12 * (i % 2), sin(a0) * 0.08)
		var t1 := Vector3(cos(a1) * 0.12, 1.0 - 0.12 * ((i + 1) % 2), sin(a1) * 0.08)
		st.add_vertex(b0)
		st.add_vertex(t0)
		st.add_vertex(b1)
		st.add_vertex(b1)
		st.add_vertex(t0)
		st.add_vertex(t1)
	st.generate_normals()
	return st.commit()

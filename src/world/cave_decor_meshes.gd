class_name CaveDecorMeshes
extends RefCounted
## Flat-shaded low-poly meshes for cave decorations, in unit space: the base
## at the origin, pointing up +Y to length 1, base radius 1 (`CaveDecor`
## scales each piece). Materials too. See docs/design/caves.md, "Decor".


const SHADER := preload("res://src/world/shaders/cave_decor.gdshader")


static func build(def: CaveDecorDef) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if def.look == &"crystal":
		_crystals(st)
	else:
		_spike(st)
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, material(def))
	return mesh


static func material(def: CaveDecorDef) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter(&"albedo", def.color)
	m.set_shader_parameter(&"glow", def.glow_color)
	m.set_shader_parameter(&"glow_energy", def.glow_energy)
	return m


## A long cone with a kink in the middle (thicker at the base), 6 sides.
static func _spike(st: SurfaceTool) -> void:
	var rings := [[0.0, 1.0], [0.35, 0.62], [0.7, 0.3]]
	var sides := 6
	for r in rings.size() - 1:
		var lo: Array = rings[r]
		var hi: Array = rings[r + 1]
		_band(st, lo[0], lo[1], hi[0], hi[1], sides, r * 0.4)
	for i in sides:
		var a := TAU * i / sides + 0.8
		var b := TAU * (i + 1) / sides + 0.8
		_tri(st, Vector3(cos(a) * 0.3, 0.7, sin(a) * 0.3), Vector3(cos(b) * 0.3, 0.7, sin(b) * 0.3), Vector3(0.0, 1.0, 0.0))


## Four pointed hexagonal prisms leaning out from one foot.
static func _crystals(st: SurfaceTool) -> void:
	var leans := [Vector3(0.0, 1.0, 0.0), Vector3(0.5, 0.8, 0.1), Vector3(-0.35, 0.75, 0.45), Vector3(-0.1, 0.7, -0.6)]
	var sizes := [1.0, 0.7, 0.55, 0.45]
	for k in leans.size():
		var axis: Vector3 = (leans[k] as Vector3).normalized()
		var length: float = sizes[k]
		var u := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.BACK).normalized()
		var v := axis.cross(u)
		var r := 0.9 * length
		var body := axis * length * 0.78
		var tip := axis * length
		for i in 6:
			var a := TAU * i / 6.0
			var b := TAU * (i + 1) / 6.0
			var da := (u * cos(a) + v * sin(a)) * r
			var db := (u * cos(b) + v * sin(b)) * r
			_tri(st, da, body + da, body + db, axis)
			_tri(st, da, body + db, db, axis)
			_tri(st, body + da, tip, body + db, axis)


static func _band(st: SurfaceTool, y0: float, r0: float, y1: float, r1: float, sides: int, twist: float) -> void:
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var a1 := a + twist + 0.4
		var b1 := b + twist + 0.4
		var p0 := Vector3(cos(a) * r0, y0, sin(a) * r0)
		var p1 := Vector3(cos(b) * r0, y0, sin(b) * r0)
		var q0 := Vector3(cos(a1) * r1, y1, sin(a1) * r1)
		var q1 := Vector3(cos(b1) * r1, y1, sin(b1) * r1)
		_tri(st, p0, q0, q1)
		_tri(st, p0, q1, p1)


## One triangle; Godot's front faces are clockwise seen from outside.
## Wound so the face looks away from `axis` (through the origin).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, axis := Vector3.UP) -> void:
	var n := (b - a).cross(c - a)
	var centre := (a + b + c) / 3.0
	var out := centre - axis * centre.dot(axis)
	if out.length_squared() < 1e-6:
		out = centre
	if n.dot(out) > 0.0:
		var t := b
		b = c
		c = t
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

class_name PartMesh
extends RefCounted
## The shape of a loose dragon part, built in code in the colours of the
## species it came from: a horn or a claw is a spike lying on the ground, a
## scale a flat plate. See docs/design/npc_dragons.md "Dragon parts".

## "<part id>/<species id>" -> Mesh
static var _cache := {}


static func build(part: PartDef, species: DragonDef) -> Mesh:
	var key := "%s/%s" % [part.id, species.id]
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := species.body_radius
	var color := species.color_horn
	match part.shape:
		&"horn":
			_spike(st, maxf(species.horn_length, 0.3) * part.size, r * 0.16 * part.size)
		&"claw":
			_spike(st, r * 0.45 * part.size, r * 0.1 * part.size)
			color = color.darkened(0.25)
		_:
			var h := r * 0.3 * part.size
			# A plate with a ridge down the middle, lying a little tilted.
			var front := Vector3(0.0, 0.03, -h)
			var back := Vector3(0.0, 0.03, h * 0.7)
			var top := Vector3(0.0, h * 0.25, 0.0)
			for side: float in [-1.0, 1.0]:
				var edge := Vector3(side * h * 0.7, 0.03, 0.0)
				_tri(st, front, edge, top)
				_tri(st, top, edge, back)
			color = species.color_body
	st.generate_normals()
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.8
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(material)
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh


## A three-sided spike lying along -Z, resting on the ground.
static func _spike(st: SurfaceTool, length: float, radius: float) -> void:
	var tip := Vector3(0.0, radius * 0.4, -length * 0.5)
	var ring: Array[Vector3] = []
	for i in 3:
		var a := TAU * i / 3.0 + PI * 0.5
		ring.append(Vector3(cos(a) * radius, radius + sin(a) * radius, length * 0.5))
	for i in 3:
		_tri(st, ring[i], ring[(i + 1) % 3], tip)
	_tri(st, ring[0], ring[2], ring[1])


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

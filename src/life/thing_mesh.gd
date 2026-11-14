class_name ThingMesh
extends RefCounted
## The shape of a loose thing (ThingDef), built in code: a bundle of dry
## grass is a sheaf of thin blades tied in the middle, a stick a forked
## branch. Lies on the ground along its local z axis. See
## docs/design/nesting.md "Materials and comfort".

## thing id -> Mesh
static var _cache := {}


static func build(def: ThingDef) -> Mesh:
	if _cache.has(def.id):
		return _cache[def.id]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0xFFFFFFFF)  # flat shading
	add_to(st, def, Transform3D.IDENTITY, hash(String(def.id)))
	st.generate_normals()
	var mesh := st.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.95
	mesh.surface_set_material(0, material)
	_cache[def.id] = mesh
	return mesh


## Adds the thing's pieces to `st` (vertex colours), placed by `at`.
static func add_to(st: SurfaceTool, def: ThingDef, at: Transform3D, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var half := def.size * 0.5
	if def.shape == &"stick":
		var from := at * Vector3(0.0, 0.06, -half)
		var to := at * Vector3(0.0, 0.08, half)
		FloraMeshes._prism(st, from, to, 0.06, 0.04, 4, def.color)
		var fork := at * Vector3(0.18, 0.08, half * 0.65)
		FloraMeshes._prism(st, at * Vector3(0.0, 0.07, half * 0.2), fork, 0.035, 0.02, 4, def.color.lightened(0.08))
		return
	# A sheaf of blades, spread at the ends, tied in the middle.
	for i in 9:
		var spread := Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(0.02, 0.14), 0.0)
		var from := at * (Vector3(spread.x, spread.y, -half) + Vector3(0.0, 0.0, rng.randf_range(0.0, 0.1)))
		var mid := at * Vector3(spread.x * 0.25, 0.08, 0.0)
		var to := at * (Vector3(spread.x, spread.y, half) - Vector3(0.0, 0.0, rng.randf_range(0.0, 0.1)))
		var color := def.color.lightened(rng.randf_range(-0.08, 0.12))
		FloraMeshes._prism(st, from, mid, 0.025, 0.02, 3, color)
		FloraMeshes._prism(st, mid, to, 0.02, 0.012, 3, color)

class_name FloraMeshes
extends RefCounted
## Builds the low-poly, flat-shaded flora meshes in code. Sizes are in metres
## at scale 1; the base of each mesh is at y = 0.


static func build(def: FloraDef) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0xFFFFFFFF)  # flat shading
	var leaf := def.color_primary
	var wood := def.color_secondary
	match def.kind:
		&"conifer":
			# The trunk runs up into the lowest branch layer.
			_prism(st, Vector3.ZERO, Vector3(0.0, 2.4, 0.0), 0.28, 0.2, 5, wood)
			_cone(st, 1.2, 2.0, 3.0, 6, leaf)
			_cone(st, 2.9, 1.55, 2.7, 6, leaf.lightened(0.06))
			_cone(st, 4.5, 1.05, 2.4, 6, leaf.lightened(0.12))
		&"broadleaf":
			# The trunk runs well up into the crown (its lumps reach down to ~2.7 m).
			_prism(st, Vector3.ZERO, Vector3(0.0, 4.0, 0.0), 0.38, 0.24, 5, wood)
			_blob(st, Vector3(0.0, 4.6, 0.0), Vector3(2.4, 1.9, 2.4), leaf, 11)
			_blob(st, Vector3(1.3, 3.8, 0.4), Vector3(1.5, 1.2, 1.5), leaf.darkened(0.08), 12)
			_blob(st, Vector3(-1.1, 4.0, -0.7), Vector3(1.6, 1.3, 1.6), leaf.lightened(0.06), 13)
		&"palm":
			_prism(st, Vector3.ZERO, Vector3(0.5, 2.6, 0.0), 0.24, 0.2, 5, wood)
			_prism(st, Vector3(0.5, 2.6, 0.0), Vector3(1.3, 5.0, 0.0), 0.2, 0.15, 5, wood)
			for i in 6:
				var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 6.0)
				var side := dir.cross(Vector3.UP) * 0.45
				var top := Vector3(1.3, 5.0, 0.0)
				_tri(st, top - side, top + side + Vector3(0.0, 0.1, 0.0), top + dir * 2.6 - Vector3(0.0, 0.9, 0.0), leaf)
		&"cactus":
			_prism(st, Vector3.ZERO, Vector3(0.0, 3.0, 0.0), 0.4, 0.34, 6, leaf)
			_prism(st, Vector3(0.0, 1.3, 0.0), Vector3(0.9, 1.5, 0.0), 0.2, 0.2, 5, leaf.darkened(0.06))
			_prism(st, Vector3(0.9, 1.4, 0.0), Vector3(0.9, 2.3, 0.0), 0.2, 0.17, 5, leaf.darkened(0.06))
			_prism(st, Vector3(0.0, 1.8, 0.0), Vector3(-0.8, 2.0, 0.2), 0.18, 0.18, 5, leaf.lightened(0.05))
			_prism(st, Vector3(-0.8, 1.9, 0.2), Vector3(-0.8, 2.7, 0.2), 0.18, 0.15, 5, leaf.lightened(0.05))
		&"dead_tree":
			_prism(st, Vector3.ZERO, Vector3(0.2, 3.4, 0.0), 0.32, 0.18, 5, wood)
			_prism(st, Vector3(0.2, 3.4, 0.0), Vector3(-0.3, 5.4, 0.3), 0.18, 0.05, 4, wood)
			_prism(st, Vector3(0.1, 2.4, 0.0), Vector3(1.5, 3.9, 0.4), 0.13, 0.04, 4, wood.lightened(0.08))
			_prism(st, Vector3(0.15, 2.9, 0.0), Vector3(-1.2, 4.0, -0.8), 0.12, 0.04, 4, wood.darkened(0.08))
		&"rock":
			_blob(st, Vector3(0.0, 0.35, 0.0), Vector3(1.0, 0.7, 0.85), leaf, 21, 0.3)
		&"crystal":
			# A low rock with pointed crystals (secondary colour) growing out.
			_blob(st, Vector3(0.0, 0.25, 0.0), Vector3(0.9, 0.5, 0.8), leaf, 61, 0.3)
			var tips: Array[Vector3] = [Vector3(0.1, 1.7, 0.0), Vector3(0.75, 1.1, 0.35), Vector3(-0.6, 1.2, -0.3), Vector3(-0.2, 0.95, 0.7), Vector3(0.45, 0.9, -0.6)]
			for i in tips.size():
				var root := Vector3(tips[i].x * 0.4, 0.3, tips[i].z * 0.4)
				var c := wood.lightened(0.08 * (i % 3))
				_prism(st, root, root.lerp(tips[i], 0.75), 0.17 - 0.015 * i, 0.15 - 0.015 * i, 5, c)
				_prism(st, root.lerp(tips[i], 0.75), tips[i], 0.15 - 0.015 * i, 0.0, 5, c.lightened(0.1))
		&"reed":
			for i in 5:
				var a := TAU * i / 5.0
				var base := Vector3(cos(a), 0.0, sin(a)) * 0.25
				var side := Vector3(-sin(a), 0.0, cos(a)) * 0.07
				_tri(st, base - side, base + side, base * 1.9 + Vector3(0.0, 1.5 + 0.25 * (i % 2), 0.0), leaf.lightened(0.05 * i))
		&"berry_bush":
			_blob(st, Vector3(0.0, 0.55, 0.0), Vector3(0.95, 0.7, 0.95), leaf, 41)
			_blob(st, Vector3(-0.55, 0.38, -0.3), Vector3(0.5, 0.4, 0.5), leaf.darkened(0.1), 42)
			# Berries: small dark-red lumps on the outside (secondary colour).
			var rng := RandomNumberGenerator.new()
			rng.seed = 43
			for i in 14:
				var a := rng.randf() * TAU
				var up := rng.randf_range(0.15, 0.95)
				var dir := Vector3(cos(a) * sqrt(1.0 - up * up), up, sin(a) * sqrt(1.0 - up * up))
				_blob(st, Vector3(0.0, 0.55, 0.0) + dir * Vector3(0.98, 0.72, 0.98), Vector3.ONE * 0.11, wood, 50 + i, 0.1)
		_:  # bush
			_blob(st, Vector3(0.0, 0.5, 0.0), Vector3(0.9, 0.65, 0.9), leaf, 31)
			_blob(st, Vector3(0.6, 0.35, 0.3), Vector3(0.55, 0.42, 0.55), leaf.darkened(0.1), 32)
	st.generate_normals()
	return st.commit()


## True for kinds made of single flat triangles, which must be drawn two-sided.
static func is_two_sided(kind: StringName) -> bool:
	return kind == &"palm" or kind == &"reed"


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	st.set_color(color)
	st.add_vertex(a)
	st.set_color(color)
	st.add_vertex(b)
	st.set_color(color)
	st.add_vertex(c)


## Cone with its base ring at `base_y`, pointing up, closed underneath (seen
## from below, a branch layer is solid and the trunk meets it).
static func _cone(st: SurfaceTool, base_y: float, radius: float, height: float, sides: int, color: Color) -> void:
	var tip := Vector3(0.0, base_y + height, 0.0)
	var middle := Vector3(0.0, base_y, 0.0)
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var pa := Vector3(cos(a) * radius, base_y, sin(a) * radius)
		var pb := Vector3(cos(b) * radius, base_y, sin(b) * radius)
		# Godot front faces are clockwise seen from outside.
		_tri(st, pa, pb, tip, color.darkened(0.05 * (i % 2)))
		_tri(st, middle, pb, pa, color.darkened(0.25))


## Tapered tube from `from` to `to`. No end caps.
static func _prism(st: SurfaceTool, from: Vector3, to: Vector3, r_from: float, r_to: float, sides: int, color: Color) -> void:
	var axis := (to - from).normalized()
	var u := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.BACK).normalized()
	var v := axis.cross(u)
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var da := u * cos(a) + v * sin(a)
		var db := u * cos(b) + v * sin(b)
		var shade := color.darkened(0.06 * (i % 2))
		_tri(st, from + da * r_from, to + da * r_to, to + db * r_to, shade)
		_tri(st, from + da * r_from, to + db * r_to, from + db * r_from, shade)


## Lumpy ball: an icosahedron stretched to `radii`, each corner pushed in or
## out by up to `jitter` (fixed by `shape_seed`, so the mesh is always the same).
static func _blob(st: SurfaceTool, center: Vector3, radii: Vector3, color: Color, shape_seed: int, jitter: float = 0.18) -> void:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var corners: Array[Vector3] = [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var faces := PackedInt32Array([
		0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1])
	var rng := RandomNumberGenerator.new()
	rng.seed = shape_seed
	for i in corners.size():
		corners[i] = center + corners[i].normalized() * radii * (1.0 + rng.randf_range(-jitter, jitter))
	for f in range(0, faces.size(), 3):
		# Godot front faces are clockwise: swap two corners of each CCW face.
		_tri(st, corners[faces[f]], corners[faces[f + 2]], corners[faces[f + 1]], color.darkened(0.12 * rng.randf()))

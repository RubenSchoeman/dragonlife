class_name CloudMeshes
extends RefCounted
## Builds a cloud's mesh from its blobs (CloudShape): each blob a lumpy
## low-poly ball (an icosahedron split once, 80 faces), flat-shaded, clipped
## flat at the cloud's base. Face colours run from the kind's base colour to
## its top colour with height. Plain (no scene tree), so it can run on any
## thread. See docs/design/clouds.md.

const FACES_PER_BLOB := 80

static var _unit_verts := PackedVector3Array()
static var _unit_faces := PackedInt32Array()


static func build(s: CloudSpec) -> ArrayMesh:
	var arrays := build_arrays(s)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The mesh arrays (vertex, normal, colour; three vertices a face).
static func build_arrays(s: CloudSpec) -> Array:
	_ensure_unit()
	var d := s.def
	var faces := _unit_faces.size() / 3
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var n := s.blob_centers.size() * faces * 3
	verts.resize(n)
	normals.resize(n)
	colors.resize(n)
	var top := maxf(1.0, s.top() - s.center.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = s.shape_seed + 17
	# Each cloud its own: lumpier or smoother, and a base darker the thicker
	# it is.
	var lump := d.lumpiness * rng.randf_range(0.7, 1.4)
	var base_col := d.color_base.darkened(rng.randf() * 0.08 + clampf(top / 1500.0, 0.0, 1.0) * 0.12)
	var corner := PackedVector3Array()
	corner.resize(_unit_verts.size())
	var k := 0
	for b in s.blob_centers.size():
		var c := s.blob_centers[b]
		var r := s.blob_radii[b]
		for i in _unit_verts.size():
			var p := c + _unit_verts[i] * r * (1.0 + rng.randf_range(-lump, lump))
			p.y = maxf(p.y, 0.0)  # flat base
			corner[i] = p
		var blob_shade := rng.randf_range(-0.04, 0.03)
		for f in faces:
			var pa := corner[_unit_faces[f * 3]]
			var pb := corner[_unit_faces[f * 3 + 1]]
			var pc := corner[_unit_faces[f * 3 + 2]]
			var nrm := (pb - pa).cross(pc - pa)
			nrm = nrm.normalized() if nrm.length_squared() > 0.000001 else Vector3.DOWN
			var h := (pa.y + pb.y + pc.y) / 3.0 / top
			var col := base_col.lerp(d.color_top, smoothstep(0.0, 0.65, h))
			col = col.darkened(blob_shade) if blob_shade >= 0.0 else col.lightened(-blob_shade)
			col = col.darkened(rng.randf() * 0.04)
			# Godot's front faces are clockwise seen from outside.
			verts[k] = pa
			verts[k + 1] = pc
			verts[k + 2] = pb
			for j in 3:
				normals[k + j] = nrm
				colors[k + j] = col
			k += 3
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	return arrays


## Number of faces a cloud's mesh has.
static func face_count(s: CloudSpec) -> int:
	return s.blob_centers.size() * FACES_PER_BLOB


## Unit icosahedron split once: 42 corners, 80 faces (counter-clockwise seen
## from outside).
static func _ensure_unit() -> void:
	if not _unit_verts.is_empty():
		return
	var t := (1.0 + sqrt(5.0)) / 2.0
	var verts: Array[Vector3] = [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	for i in verts.size():
		verts[i] = verts[i].normalized()
	var base := PackedInt32Array([
		0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1])
	var mids := {}
	var mid := func(a: int, b: int) -> int:
		var key := Vector2i(mini(a, b), maxi(a, b))
		if mids.has(key):
			return mids[key]
		verts.append(((verts[a] + verts[b]) * 0.5).normalized())
		mids[key] = verts.size() - 1
		return verts.size() - 1
	var faces := PackedInt32Array()
	for f in range(0, base.size(), 3):
		var a := base[f]
		var b := base[f + 1]
		var c := base[f + 2]
		var ab: int = mid.call(a, b)
		var bc: int = mid.call(b, c)
		var ca: int = mid.call(c, a)
		faces.append_array([a, ab, ca, b, bc, ab, c, ca, bc, ab, bc, ca])
	_unit_verts = PackedVector3Array(verts)
	_unit_faces = faces

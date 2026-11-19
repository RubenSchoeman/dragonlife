class_name CastleMeshes
extends RefCounted
## A castle's look and solid shape, built in code from its site and layout
## (CastleSite.layout()), in the castle's own frame (CastleSegment): the
## stone plinth, walls and towers with battlements, the gatehouse with its
## portcullis, the keep with a pyramid roof, arrow slits. A broken segment
## (Phase 20) is a low heap of rubble instead. Flat-shaded, vertex colours,
## one mesh per castle. Plain class (no scene tree). See
## docs/design/castles.md, "As built — Phase 15".

## The gate ramp is this much wider (m) than the opening on each side.
const RAMP_EDGE := 0.3
## The plinth reaches this far below the lowest ground under it (m).
const PLINTH_SINK := 1.5
## Battlements: merlon width, height and depth, and the gap between (m).
const MERLON := Vector3(1.0, 0.9, 0.5)
const MERLON_GAP := 1.0
## Rubble heaps are this part of the segment's height, at most RUBBLE_MAX (m).
const RUBBLE_HEIGHT := 0.3
const RUBBLE_MAX := 3.5
## The keep's roof rises this part of the keep's width.
const ROOF_PITCH := 0.45
## Arrow slits: width and height (m), and how far they stand out of the face.
const SLIT := Vector2(0.35, 1.4)
const SLIT_OUT := 0.04
## The stable's shed: post width, roof overhang and thickness, the hay rack's
## depth and height (m), and the colours of its wood and hay.
const STABLE_POST := 0.25
const STABLE_EAVE := 0.3
const STABLE_ROOF := 0.2
const HAY := Vector2(0.6, 0.8)
const WOOD := Color(0.42, 0.3, 0.19)
const HAY_COLOR := Color(0.78, 0.67, 0.33)


## The stone plinth: the whole footprint, from the top (y 0) down below the
## lowest ground.
static func plinth_box(site: CastleSite) -> AABB:
	var half := site.footprint * 0.5
	var depth := site.base - site.ground_low + PLINTH_SINK
	return AABB(Vector3(-half, -depth, -half), Vector3(site.footprint, depth, site.footprint))


## Every solid box: the plinth, each standing segment's boxes, and the
## rubble of each broken one (`broken`: segment index -> true).
static func collision_boxes(site: CastleSite, broken: Dictionary = {}) -> Array[AABB]:
	var out: Array[AABB] = [plinth_box(site)]
	for seg in site.layout().segments:
		if broken.has(seg.index):
			out.append_array(rubble_boxes(seg, site.layout_seed))
		else:
			out.append_array(seg.boxes)
	return out


## Convex solids that are not boxes (the gate ramp, the keep's roof while
## it stands): one PackedVector3Array of points each.
static func collision_hulls(site: CastleSite, broken: Dictionary = {}) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = [ramp_points(site)]
	for seg in site.layout().of_kind(&"keep"):
		if not broken.has(seg.index):
			out.append(roof_points(seg))
	return out


## The ramp down from the gate (CastleGround's): a wedge of six points, the
## two top corners at the gate, the two at its foot, the two under the
## gate's corners a little below the foot (into the ground).
static func ramp_points(site: CastleSite) -> PackedVector3Array:
	var f := CastleGround.ramp_frame(site)
	var out: Vector3 = f["out"]
	var along: Vector3 = f["along"] * (float(f["width"]) * 0.5 + RAMP_EDGE)
	var start := out * float(f["start"])
	var foot := out * (float(f["start"]) + float(f["length"]))
	var drop := Vector3.DOWN * float(f["drop"])
	var low := Vector3.DOWN * (float(f["drop"]) + PLINTH_SINK)
	return PackedVector3Array([start + along, start - along, foot + along + drop, foot - along + drop,
			start + along + low, start - along + low])


## The keep's pyramid roof: four eave corners, then the apex.
static func roof_points(seg: CastleSegment) -> PackedVector3Array:
	var b := seg.bounds
	var y := b.end.y
	var c := b.get_center()
	var rise := minf(b.size.x, b.size.z) * ROOF_PITCH
	return PackedVector3Array([
		Vector3(b.position.x, y, b.position.z), Vector3(b.end.x, y, b.position.z),
		Vector3(b.end.x, y, b.end.z), Vector3(b.position.x, y, b.end.z),
		Vector3(c.x, y + rise, c.z)])


## The heap a broken segment leaves: a low mound over most of its ground
## and tumbled blocks on it, higher in the middle. The same on every machine
## (from the castle's layout seed and the segment's index).
static func rubble_boxes(seg: CastleSegment, layout_seed: int) -> Array[AABB]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([layout_seed, seg.index, 0x7b1e])
	var b := seg.bounds
	var h := minf(b.size.y * RUBBLE_HEIGHT, RUBBLE_MAX)
	var out: Array[AABB] = []
	var mound := Vector3(b.size.x * 0.85, h * 0.4, b.size.z * 0.85)
	out.append(AABB(Vector3(b.get_center().x - mound.x * 0.5, 0.0, b.get_center().z - mound.z * 0.5), mound))
	var count := clampi(int(b.size.x * b.size.z / 6.0), 4, 14)
	for i in count:
		var size := Vector3(rng.randf_range(0.8, 2.4), rng.randf_range(0.5, 1.2), rng.randf_range(0.8, 2.4))
		size.x = minf(size.x, b.size.x)
		size.z = minf(size.z, b.size.z)
		var u := Vector2(rng.randf(), rng.randf())
		var x := lerpf(b.position.x, b.end.x - size.x, u.x)
		var z := lerpf(b.position.z, b.end.z - size.z, u.y)
		# Higher towards the middle of the heap.
		var off := Vector2(u.x - 0.5, u.y - 0.5).length() * 2.0
		var y := maxf(h - size.y, 0.0) * clampf(1.0 - off, 0.0, 1.0) * rng.randf_range(0.5, 1.0)
		out.append(AABB(Vector3(x, y, z), size))
	return out


## The whole castle as one mesh, `broken` segments as rubble.
static func build(site: CastleSite, broken: Dictionary = {}) -> ArrayMesh:
	var def := site.def
	var layout := site.layout()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([site.layout_seed, 0x3e5])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0xFFFFFFFF)  # flat shading
	var stone := def.stone_color
	_box(st, plinth_box(site), stone.darkened(0.18), false)
	_ramp(st, ramp_points(site), stone.darkened(0.12))
	for seg in layout.segments:
		if broken.has(seg.index):
			for r in rubble_boxes(seg, site.layout_seed):
				_box(st, r, stone.darkened(rng.randf_range(0.05, 0.25)), false)
			continue
		var tone := stone.lightened(rng.randf_range(-0.05, 0.05))
		for box in seg.boxes:
			_box(st, box, tone, false)
		match seg.kind:
			&"wall":
				_battlements(st, seg.bounds, _outward(seg), tone)
			&"tower":
				for side in 4:
					_battlements(st, seg.bounds, _SIDES[side], tone)
				_slits(st, seg.bounds, [seg.bounds.size.y * 0.55], stone.darkened(0.7))
			&"gate":
				_battlements(st, seg.bounds, _outward(seg), tone)
				_battlements(st, seg.bounds, -_outward(seg), tone)
				_portcullis(st, seg, def.roof_color.darkened(0.45))
			&"keep":
				var rows: Array[float] = [seg.bounds.size.y * 0.35, seg.bounds.size.y * 0.7]
				_slits(st, seg.bounds, rows, stone.darkened(0.7))
				_roof(st, roof_points(seg), def.roof_color)
	if layout.stable.has_volume():
		_stable(st, layout.stable, def.roof_color)
	st.generate_normals()
	var mesh := st.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	mesh.surface_set_material(0, material)
	return mesh


## Outward directions of the sides (0 +z, 1 +x, 2 -z, 3 -x).
const _SIDES: Array[Vector3] = [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0)]


static func _outward(seg: CastleSegment) -> Vector3:
	return _SIDES[seg.side] if seg.side >= 0 else Vector3(0, 0, 1)


## Merlons along the top edge of `b` that faces `out` (a unit axis).
static func _battlements(st: SurfaceTool, b: AABB, out: Vector3, color: Color) -> void:
	var along := Vector3(absf(out.z), 0.0, absf(out.x))  # x or z
	var length := b.size.dot(along)
	var count := maxi(int((length + MERLON_GAP) / (MERLON.x + MERLON_GAP)), 1)
	var used := count * MERLON.x + (count - 1) * MERLON_GAP
	var start := b.position.dot(along) + (length - used) * 0.5
	var edge := b.get_center() + out * (b.size.dot(out.abs()) * 0.5 - MERLON.z * 0.5)
	for i in count:
		var a := start + i * (MERLON.x + MERLON_GAP)
		var centre := edge * (Vector3.ONE - along) + along * (a + MERLON.x * 0.5)
		centre.y = b.end.y + MERLON.y * 0.5
		var size := along * MERLON.x + out.abs() * MERLON.z + Vector3(0.0, MERLON.y, 0.0)
		_box(st, AABB(centre - size * 0.5, size), color, false)


## A dark arrow slit in the middle of each face of `b` at each height in `rows`.
static func _slits(st: SurfaceTool, b: AABB, rows: Array, color: Color) -> void:
	var c := b.get_center()
	for y: float in rows:
		for out in _SIDES:
			var along := Vector3(absf(out.z), 0.0, absf(out.x))
			var face := c + out * (b.size.dot(out.abs()) * 0.5)
			var centre := Vector3(face.x, b.position.y + y, face.z)
			var size := along * SLIT.x + Vector3(0.0, SLIT.y, 0.0) + out.abs() * SLIT_OUT * 2.0
			_box(st, AABB(centre - size * 0.5, size), color, false)


## A half-raised wooden portcullis under the gate's lintel.
static func _portcullis(st: SurfaceTool, seg: CastleSegment, color: Color) -> void:
	if seg.boxes.size() < 3:
		return
	var lintel := seg.boxes[2]
	var b := seg.bounds
	var out := _outward(seg)
	var along := Vector3(absf(out.z), 0.0, absf(out.x))
	var bottom := lintel.position.y * 0.6
	var c := b.get_center()
	var width := lintel.size.dot(along)
	var size := along * width + out.abs() * 0.3 + Vector3(0.0, lintel.position.y - bottom, 0.0)
	var centre := Vector3(c.x, bottom + size.y * 0.5, c.z)
	_box(st, AABB(centre - size * 0.5, size), color, false)


## The gate ramp (`p`: ramp_points): its slope and its two sides.
static func _ramp(st: SurfaceTool, p: PackedVector3Array, color: Color) -> void:
	var middle := (p[0] + p[1] + p[2] + p[3] + p[4] + p[5]) / 6.0
	_quad(st, p[0], p[1], p[3], p[2], (p[0] + p[3]) * 0.5 - middle, color.lightened(0.04))
	for side: Array in [[0, 2, 4], [1, 3, 5]]:
		var a := p[side[0]]
		_tri_out(st, a, p[side[1]], p[side[2]], (a + p[side[1]] + p[side[2]]) / 3.0 - middle, color.darkened(0.04))


## The keep's pyramid roof (`p`: four eave corners, then the apex).
static func _roof(st: SurfaceTool, p: PackedVector3Array, color: Color) -> void:
	for i in 4:
		var a := p[i]
		var b := p[(i + 1) % 4]
		_tri_out(st, a, b, p[4], (a + b) * 0.5 - Vector3(p[4].x, a.y, p[4].z), color.darkened(0.06 * (i % 2)))


## The stable's open shed over `b` (the layout's `stable`): a post at each
## corner, a plank roof, and a hay rack along the side nearest the walls.
static func _stable(st: SurfaceTool, b: AABB, roof: Color) -> void:
	var lo := b.position
	var hi := b.end
	var p := STABLE_POST
	for c: Vector2 in [Vector2(lo.x, lo.z), Vector2(hi.x - p, lo.z), Vector2(hi.x - p, hi.z - p), Vector2(lo.x, hi.z - p)]:
		_box(st, AABB(Vector3(c.x, 0.0, c.y), Vector3(p, b.size.y, p)), WOOD, false)
	var e := STABLE_EAVE
	_box(st, AABB(Vector3(lo.x - e, b.size.y, lo.z - e), Vector3(b.size.x + 2.0 * e, STABLE_ROOF, b.size.z + 2.0 * e)), roof.darkened(0.1), true)
	var mid := b.get_center()
	var rack: AABB
	if absf(mid.x) > absf(mid.z):
		var x := hi.x - HAY.x if mid.x > 0.0 else lo.x
		rack = AABB(Vector3(x, 0.0, lo.z + p), Vector3(HAY.x, HAY.y, b.size.z - 2.0 * p))
	else:
		var z := hi.z - HAY.x if mid.z > 0.0 else lo.z
		rack = AABB(Vector3(lo.x + p, 0.0, z), Vector3(b.size.x - 2.0 * p, HAY.y, HAY.x))
	_box(st, rack, HAY_COLOR, false)


## A box with flat faces (`bottom`: also the face underneath).
## Public helpers for other code-built meshes (FarmMeshes): a box, a quad and
## a triangle facing `out`, flat-shaded with a vertex colour.
static func box(st: SurfaceTool, b: AABB, color: Color, bottom: bool = false) -> void:
	_box(st, b, color, bottom)


static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, color: Color) -> void:
	_quad(st, a, b, c, d, out, color)


static func tri_out(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out: Vector3, color: Color) -> void:
	_tri_out(st, a, b, c, out, color)


static func _box(st: SurfaceTool, b: AABB, color: Color, bottom: bool) -> void:
	var lo := b.position
	var hi := b.end
	var v := [
		Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, lo.y, hi.z), Vector3(lo.x, lo.y, hi.z),
		Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)]
	_quad(st, v[4], v[5], v[6], v[7], Vector3.UP, color.lightened(0.04))
	_quad(st, v[0], v[1], v[5], v[4], Vector3.FORWARD, color)
	_quad(st, v[1], v[2], v[6], v[5], Vector3.RIGHT, color.darkened(0.04))
	_quad(st, v[2], v[3], v[7], v[6], Vector3.BACK, color)
	_quad(st, v[3], v[0], v[4], v[7], Vector3.LEFT, color.darkened(0.04))
	if bottom:
		_quad(st, v[0], v[1], v[2], v[3], Vector3.DOWN, color.darkened(0.1))


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, color: Color) -> void:
	_tri_out(st, a, b, c, out, color)
	_tri_out(st, a, c, d, out, color)


## A triangle facing `out` (the winding is turned to match). Godot's front
## faces wind clockwise seen from the front, so (b - a) x (c - a) points
## away from `out`; the other way round the faces are culled and the castle
## shows only its insides.
static func _tri_out(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out: Vector3, color: Color) -> void:
	if (b - a).cross(c - a).dot(out) > 0.0:
		var t := b
		b = c
		c = t
	FloraMeshes._tri(st, a, b, c, color)

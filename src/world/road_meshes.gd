class_name RoadMeshes
extends RefCounted
## A road's look: a flat-shaded ribbon draped on the terrain shape LIFT m
## over the ground, with a sloping verge each side that sinks into the
## ground so the edge does not float. Built in pieces of PIECE_SAMPLES steps
## (RoadLayer builds those in draw range). A step whose ground was dug
## (the edit log, known on every machine) is left out, so a road over a
## hole does not hang in the air. Plain class (no scene tree). See
## docs/design/farms.md, "As built — Phase 24".

## The ribbon is resampled every STEP m along its line (m).
const STEP := 2.0
## Steps a piece (m: PIECE_SAMPLES × STEP).
const PIECE_SAMPLES := 48
## Drawn this far over the ground (m).
const LIFT := 0.08
## The verge: this wide (m) each side, its outer edge this far under the
## ground (m).
const VERGE := 0.5
const VERGE_SINK := 0.12
## A step is left out when the ground at its middle or an edge is within a
## dug sphere grown by this (m).
const DUG_MARGIN := 0.3
## Colours: castle roads are gravel, farm tracks earth.
const CASTLE_COLOR := Color(0.5, 0.46, 0.38)
const FARM_COLOR := Color(0.44, 0.35, 0.24)
const VERGE_DARKEN := 0.18


## The line resampled every STEP m (x, z); the first and last points kept.
static func samples(line: PackedVector3Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	if line.size() < 2:
		return out
	out.append(Vector2(line[0].x, line[0].z))
	var carry := 0.0  # distance walked since the last sample
	for i in line.size() - 1:
		var p := Vector2(line[i].x, line[i].z)
		var q := Vector2(line[i + 1].x, line[i + 1].z)
		var seg := p.distance_to(q)
		var at := STEP - carry
		while at < seg:
			out.append(p.lerp(q, at / seg))
			at += STEP
		carry = seg - (at - STEP)
	var end := Vector2(line[line.size() - 1].x, line[line.size() - 1].z)
	if out[out.size() - 1].distance_to(end) > 0.2 * STEP:
		out.append(end)
	else:
		out[out.size() - 1] = end
	return out


## How many pieces `n` samples make.
static func piece_count(n: int) -> int:
	return 0 if n < 2 else ceili(float(n - 1) / PIECE_SAMPLES)


## The first and last sample of piece `i` (the last is the next one's first).
static func piece_range(n: int, i: int) -> Vector2i:
	return Vector2i(i * PIECE_SAMPLES, mini((i + 1) * PIECE_SAMPLES, n - 1))


## Flat box of a piece's samples, grown by `margin`.
static func piece_bounds(pts: PackedVector2Array, i: int, margin: float) -> Rect2:
	var r := piece_range(pts.size(), i)
	var box := Rect2(pts[r.x], Vector2.ZERO)
	for k in range(r.x + 1, r.y + 1):
		box = box.expand(pts[k])
	return box.grow(margin)


## The left-hand unit side of sample `k` (flat; along the line's turn).
static func side_at(pts: PackedVector2Array, k: int) -> Vector2:
	var prev := pts[maxi(k - 1, 0)]
	var next := pts[mini(k + 1, pts.size() - 1)]
	var dir := (next - prev).normalized()
	return Vector2(-dir.y, dir.x)


## Piece `i` of a road (`pts` from `samples`) as a mesh with its vertices
## relative to `origin` (world); null when every step of it is dug away.
## `edit_log` may be null (nothing dug).
static func build(pts: PackedVector2Array, i: int, width: float, color: Color, shape: TerrainShape,
		origin: Vector3, edit_log: EditLog = null, material: Material = null) -> ArrayMesh:
	var r := piece_range(pts.size(), i)
	var half := width * 0.5
	# Per sample: verge left, road left, road right, verge right.
	var rows: Array[PackedVector3Array] = []
	var dug := PackedByteArray()
	for k in range(r.x, r.y + 1):
		var c := pts[k]
		var side := side_at(pts, k)
		var row := PackedVector3Array()
		for off: float in [half + VERGE, half, -half, -half - VERGE]:
			var p := c + side * off
			var lift := LIFT if absf(off) <= half else -VERGE_SINK
			row.append(Vector3(p.x, shape.height_at(p.x, p.y) + lift, p.y) - origin)
		rows.append(row)
		var gone := false
		if edit_log != null:
			for at: Vector3 in [row[1], row[2], (row[1] + row[2]) * 0.5]:
				var ground := at + origin - Vector3(0.0, LIFT, 0.0)
				if edit_log.is_dug(ground, -DUG_MARGIN):
					gone = true
					break
		dug.append(1 if gone else 0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0xFFFFFFFF)  # flat shading
	var verge := color.darkened(VERGE_DARKEN)
	var tris := 0
	for k in rows.size() - 1:
		if dug[k] or dug[k + 1]:
			continue
		var a := rows[k]
		var b := rows[k + 1]
		# A little shade by place, so a long road is not one flat colour.
		var shade := color.lightened(_noise(pts[r.x + k]) * 0.06)
		_quad(st, a[1], a[2], b[2], b[1], shade)
		_quad(st, a[0], a[1], b[1], b[0], verge)
		_quad(st, a[2], a[3], b[3], b[2], verge)
		tris += 6
	if tris == 0:
		return null
	st.generate_normals()
	var mesh := st.commit()
	if material != null:
		mesh.surface_set_material(0, material)
	return mesh


## The vertex-coloured material roads are drawn with.
static func make_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	return material


static func color_of(r: RoadEdge) -> Color:
	return CASTLE_COLOR if r.kind == RoadEdge.CASTLE else FARM_COLOR


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	CastleMeshes.tri_out(st, a, b, c, Vector3.UP, color)
	CastleMeshes.tri_out(st, a, c, d, Vector3.UP, color)


## -1..1 from a place, the same on every machine.
static func _noise(p: Vector2) -> float:
	var h := hash(Vector2i(floori(p.x / 4.0), floori(p.y / 4.0)))
	return float(h % 2001) / 1000.0 - 1.0

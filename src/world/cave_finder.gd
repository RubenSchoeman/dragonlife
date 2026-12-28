class_name CaveFinder
extends RefCounted
## Finds caves of each kind in the generated terrain (`TerrainShape`), for the
## console (`cave find|go`) and the scenarios. Plain class; reads only the
## seed's formulas, not dug edits. See docs/design/caves.md.

const NAMES := {TerrainShape.TUNNEL: "tunnel", TerrainShape.NOODLE: "noodle", TerrainShape.CAVERN: "cavern"}
## Clear height (m) over the floor a find needs, by kind.
const HEADROOM := {TerrainShape.TUNNEL: 5.0, TerrainShape.NOODLE: 1.5, TerrainShape.CAVERN: 12.0}
## Grid step (m) of the search and the depths looked at.
const STEP := 24.0
const DEPTH_FROM := 12.0
const DEPTH_TO := 160.0
const DEPTH_STEP := 4.0


## Kind name ("tunnel", "noodle", "cavern") to the kind index, or -1.
static func kind_of(name: String) -> int:
	for k: int in NAMES:
		if NAMES[k] == name:
			return k
	return -1


## A point in a cave of `kind` near `from` (x, z), 1 m above its floor with
## at least HEADROOM clear above; Vector3.INF if none within `max_radius`.
static func find(shape: TerrainShape, from: Vector2, kind: int, max_radius: float = 1500.0) -> Vector3:
	for ring in int(max_radius / STEP) + 1:
		for cell in TerrainShape._ring_points(ring):
			var x := from.x + cell.x * STEP
			var z := from.y + cell.y * STEP
			var f := shape.sample(x, z)
			var h := f[0]
			if h < TerrainShape.CAVE_LAND_TO:
				continue
			var d := DEPTH_FROM
			while d <= DEPTH_TO:
				var y := h - d
				if shape.sdf_with_height(x, y, z, h, f[4]) > 0.0 and _is_kind(shape, x, y, z, h, f[4], kind):
					var spot := _on_floor(shape, Vector3(x, y, z))
					if spot != Vector3.INF and clear_above(shape, spot) >= HEADROOM[kind]:
						return spot
				d += DEPTH_STEP
	return Vector3.INF


## The kind of cave at `p` (TUNNEL, NOODLE, CAVERN; caverns first), or -1 in rock.
static func kind_at(shape: TerrainShape, p: Vector3) -> int:
	var f := shape.sample(p.x, p.z)
	if shape.sdf_with_height(p.x, p.y, p.z, f[0], f[4]) <= 0.0:
		return -1
	var parts := shape.cave_parts(p.x, p.y, p.z, f[0], f[4])
	for k: int in [TerrainShape.CAVERN, TerrainShape.TUNNEL, TerrainShape.NOODLE]:
		if parts[k] > 0.0:
			return k
	return -1


## Air straight above `p` (m), up to 80.
static func clear_above(shape: TerrainShape, p: Vector3) -> float:
	var t := 0.0
	while t < 80.0 and shape.sdf_at(p.x, p.y + t, p.z) > 0.0:
		t += 0.5
	return t


static func _is_kind(shape: TerrainShape, x: float, y: float, z: float, h: float, mouth: float, kind: int) -> bool:
	var parts := shape.cave_parts(x, y, z, h, mouth)
	if parts[kind] <= 0.0:
		return false
	# A tunnel or noodle that runs through a cavern counts as the cavern.
	return kind == TerrainShape.CAVERN or parts[TerrainShape.CAVERN] <= 0.0


## 1 m above the floor under `p` (within 60 m), or Vector3.INF.
static func _on_floor(shape: TerrainShape, p: Vector3) -> Vector3:
	var t := 0.0
	while t < 60.0:
		if shape.sdf_at(p.x, p.y - t, p.z) <= 0.0:
			return Vector3(p.x, p.y - t + 1.0, p.z)
		t += 0.5
	return Vector3.INF

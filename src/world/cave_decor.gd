class_name CaveDecor
extends RefCounted
## Places cave decorations (`CaveDecorDef`) in a 32 m cell from the seed: the
## same on every machine, from the generated terrain only (`TerrainShape`).
## Columns through the cell find cave floors and ceilings; each kind takes a
## share of the spots that fit it. Plain class (runs on worker threads).
## See docs/design/caves.md, "Decor".

const CELL := 32.0
## Columns per side of a cell (4 m apart, jittered).
const COLUMNS := 8
## The scan down each column: from this depth (m) to the caves' end.
const SCAN_FROM := 8.0
const SCAN_TO := TerrainShape.CAVE_DEEP_TO
const STEP := 1.5
## A piece's base sits this share of its radius inside the rock.
const SINK := 0.5
## A piece is at most this share of the clear height over (or under) it.
const MAX_SHARE := 0.6
## Air pockets lower than this (m) are not caves.
const MIN_CLEAR := 1.0


static func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL), floori(z / CELL))


## Cave floors and ceilings in `cell`: each [position (on the surface),
## floor? (bool), clear height (m) to the other side, depth (m) under the land].
static func spots(shape: TerrainShape, world_seed: int, cell: Vector2i) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world_seed, cell.x, cell.y, 77])
	var out := []
	var size := CELL / COLUMNS
	for i in COLUMNS:
		for j in COLUMNS:
			var x := (cell.x * CELL) + (i + rng.randf_range(0.15, 0.85)) * size
			var z := (cell.y * CELL) + (j + rng.randf_range(0.15, 0.85)) * size
			_scan(shape, x, z, out)
	return out


## Down one column: rock to air is a ceiling, air to rock a floor.
static func _scan(shape: TerrainShape, x: float, z: float, out: Array) -> void:
	var f := shape.sample(x, z)
	var h := f[0]
	if h < TerrainShape.CAVE_LAND_FROM:
		return
	var mouth := f[4]
	var sdf := func(y: float) -> float: return shape.sdf_with_height(x, y, z, h, mouth)
	var y := h - SCAN_FROM
	var prev := float(sdf.call(y))
	var ceiling_y := NAN  # the ceiling over the air we are in (NAN: unknown)
	var pending := -1     # index in `out` of a ceiling waiting for its floor
	while y > h - SCAN_TO:
		var ny := y - STEP
		var v := float(sdf.call(ny))
		if (prev < 0.0) != (v < 0.0):
			var at := _edge(sdf, y, ny)
			if prev < 0.0:
				# Into air: a ceiling.
				ceiling_y = at
				out.append([Vector3(x, at, z), false, 0.0, h - at])
				pending = out.size() - 1
			else:
				# Onto rock: a floor.
				var clear := ceiling_y - at if not is_nan(ceiling_y) else 0.0
				if pending >= 0:
					if clear >= MIN_CLEAR:
						out[pending][2] = clear
					else:
						out.remove_at(pending)
					pending = -1
				if clear >= MIN_CLEAR:
					out.append([Vector3(x, at, z), true, clear, h - at])
				ceiling_y = NAN
		prev = v
		y = ny
	if pending >= 0:
		out.remove_at(pending)  # no floor found under it


## Height of the surface between `hi` and `lo` (sdf changes sign), halved 5 times.
static func _edge(sdf: Callable, hi: float, lo: float) -> float:
	var top_rock := float(sdf.call(hi)) < 0.0
	for k in 5:
		var mid := (hi + lo) * 0.5
		if (float(sdf.call(mid)) < 0.0) == top_rock:
			hi = mid
		else:
			lo = mid
	return (hi + lo) * 0.5


## Pieces of each kind in `cell`: id -> Array of Transform3D (world space; the
## mesh's base at the origin, its axis +Y scaled to the length, X and Z to the
## radius). Kinds are tried rarest first; one piece a spot.
static func place(shape: TerrainShape, world_seed: int, cell: Vector2i, defs: Array) -> Dictionary:
	var sorted := defs.duplicate()
	sorted.sort_custom(func(a: CaveDecorDef, b: CaveDecorDef) -> bool:
		return a.chance < b.chance or (a.chance == b.chance and String(a.id) < String(b.id)))
	var out := {}
	for d: CaveDecorDef in sorted:
		out[d.id] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world_seed, cell.x, cell.y, 991])
	for spot: Array in spots(shape, world_seed, cell):
		var pos: Vector3 = spot[0]
		var on_floor: bool = spot[1]
		var clear: float = spot[2]
		var depth: float = spot[3]
		for d: CaveDecorDef in sorted:
			var roll := rng.randf()
			if (d.place == &"floor") != on_floor or depth < d.depth_min or depth > d.depth_max or clear < d.clearance:
				continue
			if roll >= d.chance:
				continue
			out[d.id].append(piece(d, pos, on_floor, clear, rng))
			break
	return out


## One piece of `d` at `pos` (on a floor or a ceiling), `clear` m of air past it.
static func piece(d: CaveDecorDef, pos: Vector3, on_floor: bool, clear: float, rng: RandomNumberGenerator) -> Transform3D:
	var r := rng.randf()
	var length := minf(lerpf(d.length_min, d.length_max, r * r), clear * MAX_SHARE)
	var radius := length * d.thickness
	var basis := Basis(Vector3.UP, rng.randf() * TAU)
	basis = Basis(Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU), rng.randf() * d.lean) * basis
	if not on_floor:
		basis = Basis(Vector3.RIGHT, PI) * basis
	var axis := basis.y
	basis = basis.scaled_local(Vector3(radius, length, radius))
	return Transform3D(basis, pos - axis * radius * SINK)

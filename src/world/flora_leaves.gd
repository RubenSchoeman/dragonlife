class_name FloraLeaves
extends RefCounted
## Gives the trees of FloraMeshes their leaves: hundreds of small triangles
## over each crown, as the grass is made of blades, in five levels of detail.
## Which one a tree wears depends on how far off it is and on the Leaf distance
## option. See docs/design/trees.md, "Leaves".
##
## FloraMeshes marks what each triangle is in its colour's alpha: LEAF, VINE or
## WOOD. The meshes made here carry in UV: x = 1 on leaves (they take the
## tree's own tint), y = 1 at a leaf's tip (it flutters).

## Levels of detail, finest first. SIMPLE is the bare shape in leaf colours.
enum { CLOSE, FULL, THIN, SPARSE, SIMPLE }
const LEVELS := 5
## Leaves per level, as a share of LEAVES; fewer leaves are bigger ones.
const SHARE: Array[float] = [2.4, 1.0, 0.22, 0.06]
const SIZE: Array[float] = [0.67, 1.0, 1.97, 2.7]
## A tree wears CLOSE, FULL or THIN while less than this (m) off. Nine trees
## in ten stand past THIN_TO when every tree has leaves: SPARSE is the level
## that must be cheap.
const CLOSE_TO := 64.0
const FULL_TO := 250.0
const THIN_TO := 700.0
## Leaves on a crown at FULL, by kind of crown.
const LEAVES := {&"redwood": 1480, &"conifer": 1000, &"spruce": 1000}
const LEAVES_OTHER := 760
## A leaf's length (m at scale 1) at FULL; a redwood is drawn three times as big.
const LENGTH := {&"redwood": 0.32}
const LENGTH_OTHER := 0.6
## The leaves that fill a crown at CLOSE and FULL: their length as a share of
## LENGTH, their width as a share of that, and their area over the crown's.
const FILL_SIZE: Array[float] = [1.3, 1.6]
const FILL_WIDTH := 0.85
const FILL_COVER := 1.5
## Conifers whose bare shape has no trunk above its lowest layer.
const STUMPED: Array[StringName] = [&"conifer", &"spruce"]
const CONIFERS: Array[StringName] = [&"conifer", &"spruce", &"redwood"]
## Climbable kinds with nothing to hang leaves on.
const BARE: Array[StringName] = [&"cactus", &"dead_tree", &"snag"]
## The colour leaves lean to, so that woods and grass belong together.
const GRASS := Color(0.4, 0.58, 0.2)
## SIMPLE crowns are this much darker than their colour: as dark as a leafy
## crown with its small shadows looks from afar.
const SIMPLE_SHADE := 0.24


static func has_leaves(def: FloraDef) -> bool:
	return def.climbable and not BARE.has(def.kind)


## The level for a tree at least `metres` off, with leaves out to `leafy` m.
static func level_at(metres: float, leafy: float) -> int:
	if metres >= leafy:
		return SIMPLE
	if metres < CLOSE_TO:
		return CLOSE
	if metres < FULL_TO:
		return FULL
	return THIN if metres < THIN_TO else SPARSE


static func mesh(surface: Array) -> ArrayMesh:
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
	return out


## The surface arrays of `def`'s tree at `level` (pure: safe on a worker).
static func arrays(def: FloraDef, level: int) -> Array:
	var src := FloraMeshes.arrays(def)
	var v: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var col: PackedColorArray = src[Mesh.ARRAY_COLOR]
	var out := Surface.new()
	out.one_color = level > FULL
	var crown := Crown.new()
	crown.conifer = CONIFERS.has(def.kind)
	crown.color = def.color_primary.lerp(GRASS, 0.22) if def.color_primary.g > def.color_primary.r else def.color_primary
	crown.color.a = 1.0
	var vines: Array[int] = []
	for i in range(0, v.size(), 3):
		var a := v[i]
		var b := v[i + 1]
		var c := v[i + 2]
		if col[i].a > 0.75:
			crown.add(a, b, c)
		elif col[i].a > 0.25:
			vines.append(i)
		else:
			# Bark: darker at the foot.
			var n := _face(a, b, c)
			for p: Vector3 in [a, b, c]:
				out.put(p, n, col[i].darkened(0.25 * clampf(1.0 - p.y / 1.5, 0.0, 1.0)), 0.0, 0.0)
	crown.done()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([def.id, level])
	for i in vines:
		if level == SPARSE and (def.kind != &"willow" or i / 18 % 2 == 0):
			continue  # vines cannot be made out; a willow keeps every other strand
		_vine(out, v[i], v[i + 1], v[i + 2], col[i], level, rng)
	if def.kind == &"palm" and level != SIMPLE:
		_fronds(out, crown, level, rng)
		return out.finish()
	if level <= FULL:
		if STUMPED.has(def.kind):
			_trunk_top(out, def)
		_fill(out, crown, float(LENGTH.get(def.kind, LENGTH_OTHER)) * FILL_SIZE[level], rng)
	else:
		_crown_shape(out, crown, level)
	if level != SIMPLE:
		_leaves(out, crown, int(LEAVES.get(def.kind, LEAVES_OTHER) * SHARE[level]),
				float(LENGTH.get(def.kind, LENGTH_OTHER)) * SIZE[level], rng)
	return out.finish()


## The inside of a crown near by: big dark leaves lying a little way in, so
## that it is not seen through, where further off the crown's own shape does
## that. Under a conifer's layers they spread out from the trunk like boughs.
static func _fill(out: Surface, crown: Crown, length: float, rng: RandomNumberGenerator) -> void:
	var carry := 0.0
	for i in range(0, crown.points.size(), 3):
		var a := crown.points[i]
		var ab := crown.points[i + 1] - a
		var ac := crown.points[i + 2] - a
		var n := _face(a, crown.points[i + 1], crown.points[i + 2])
		carry += _area(a, a + ab, a + ac) * FILL_COVER / (length * length * FILL_WIDTH * 0.5)
		while carry >= 1.0:
			carry -= 1.0
			var u := rng.randf()
			var w := rng.randf()
			if u + w > 1.0:
				u = 1.0 - u
				w = 1.0 - w
			var p := a + ab * u + ac * w
			var size := length * rng.randf_range(0.75, 1.25)
			var dir := _any(rng)
			var flat := n
			if not crown.conifer:
				p = crown.middle.lerp(p, rng.randf_range(0.7, 0.92))
				dir += Vector3.DOWN * 0.3
			elif crown.leafy(i):
				p -= n * length * rng.randf_range(0.2, 0.5)
				dir = dir * 0.5 + Vector3.DOWN
			else:
				var out_from := Vector3(p.x, 0.0, p.z).normalized()
				p += Vector3.UP * length * rng.randf_range(0.0, 0.5)
				dir = dir * 0.35 + out_from + Vector3.DOWN * rng.randf_range(0.0, 0.5)
				flat = Vector3.UP
			dir = (dir - flat * dir.dot(flat) * 0.75).normalized()
			var side := dir.cross(flat + _any(rng) * 0.35).normalized() * size * FILL_WIDTH * 0.5
			out.leaf(p - dir * size * 0.5, side, p + dir * size * 0.5, crown.normal(p, n),
					crown.shade(p.y, n.y).darkened(rng.randf_range(0.2, 0.36)))


## The bare shape's trunk ends in the lowest layer of these kinds: the rest of
## it, seen between the leaves now.
static func _trunk_top(out: Surface, def: FloraDef) -> void:
	var wood := def.color_secondary.darkened(0.15)
	for i in 4:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 4.0)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / 4.0)
		var top := Vector3(0.0, 6.2, 0.0)
		for p: Vector3 in [a * 0.19 + Vector3.UP * 1.5, top, b * 0.19 + Vector3.UP * 1.5]:
			out.put(p, (a + b).normalized(), wood, 0.0, 0.0)


## The crown's own shape: all there is at SIMPLE, else (THIN, SPARSE) the dark
## inside that the leaves stand on.
static func _crown_shape(out: Surface, crown: Crown, level: int) -> void:
	var shrink := 1.0 if level == SIMPLE or crown.conifer else 0.9
	for i in range(0, crown.points.size(), 3):
		var n := _face(crown.points[i], crown.points[i + 1], crown.points[i + 2])
		for k in 3:
			var p := crown.points[i + k]
			out.put((p - crown.middle) * shrink + crown.middle, crown.normal(p, n),
					crown.shade(p.y, n.y).darkened(SIMPLE_SHADE if level == SIMPLE else 0.3), 1.0, 0.0)


## `count` leaves of `length` m spread evenly over the crown: hanging down the
## branch layers of a conifer, standing out all ways from any other.
static func _leaves(out: Surface, crown: Crown, count: int, length: float, rng: RandomNumberGenerator) -> void:
	var area := 0.0
	for i in range(0, crown.points.size(), 3):
		if crown.leafy(i):
			area += _area(crown.points[i], crown.points[i + 1], crown.points[i + 2])
	var carry := 0.0
	for i in range(0, crown.points.size(), 3):
		if not crown.leafy(i):
			continue
		var a := crown.points[i]
		var ab := crown.points[i + 1] - a
		var ac := crown.points[i + 2] - a
		var n := _face(a, crown.points[i + 1], crown.points[i + 2])
		carry += _area(a, a + ab, a + ac) / area * count
		while carry >= 1.0:
			carry -= 1.0
			var u := rng.randf()
			var w := rng.randf()
			if u + w > 1.0:
				u = 1.0 - u
				w = 1.0 - w
			var p := a + ab * u + ac * w
			var dir: Vector3
			var size := length * rng.randf_range(0.7, 1.3)
			var width := 0.62
			if crown.conifer:
				width = 0.5
				dir = (Vector3.DOWN + n * n.y).normalized() + n * 0.35 + _any(rng) * 0.4
				if Vector2(p.x, p.z).length() < 0.16:
					dir = Vector3.UP + _any(rng) * 0.25  # the pointed top
			else:
				dir = n * 0.7 + _any(rng) * 0.9 + Vector3.DOWN * 0.1
			dir = dir.normalized()
			var side := dir.cross(n + _any(rng) * 0.5).normalized() * size * width * 0.5
			out.leaf(p - dir * size * 0.3, side, p + dir * size * 0.7, crown.normal(p, n),
					crown.shade(p.y, n.y).lightened(0.05).darkened(0.12 * rng.randf()))


## A strand hanging from a crown or winding up a trunk: itself, and from FULL
## up small leaves along it.
static func _vine(out: Surface, a: Vector3, b: Vector3, c: Vector3, color: Color, level: int, rng: RandomNumberGenerator) -> void:
	var n := _face(a, b, c)
	var solid := Color(color.darkened(0.12), 1.0)
	for p: Vector3 in [a, b, c]:
		out.put(p, n, solid, 1.0, 0.0)
	if level > FULL:
		return
	var area := _area(a, b, c)
	var size := clampf(sqrt(area) * 0.6, 0.17, 0.34)
	var many := area * (24.0 if level == CLOSE else 10.0)
	for i in int(many) + (1 if rng.randf() < fposmod(many, 1.0) else 0):
		var p := a.lerp(b, rng.randf()).lerp(c, rng.randf())
		var dir := (n * 0.6 + Vector3.DOWN * 1.1 + _any(rng) * 0.4).normalized()
		var long := size * rng.randf_range(0.7, 1.3)
		var side := dir.cross(n + _any(rng) * 0.5).normalized() * long * 0.3
		out.leaf(p - dir * long * 0.2, side, p + dir * long * 0.8, (n + Vector3.UP * 0.4).normalized(), solid.lightened(0.12 * rng.randf()))


## A palm's head: arching fronds, each a row of narrow leaves on both sides.
static func _fronds(out: Surface, crown: Crown, level: int, rng: RandomNumberGenerator) -> void:
	var top := Vector3(1.3, 5.0, 0.0)  # FloraMeshes' palm
	var fronds := 10
	var rows: int = [16, 10, 4, 2][level]
	for f in fronds:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU * f / fronds + rng.randf_range(-0.15, 0.15))
		var side := dir.cross(Vector3.UP)
		var reach := rng.randf_range(2.3, 2.9)
		var lift := rng.randf_range(0.5, 1.3)
		for i in rows:
			var t := (i + 0.5) / rows
			var p := top + dir * reach * t + Vector3.UP * (lift * t - (lift + 1.3) * t * t)
			var size := 0.75 * sin(PI * (0.18 + 0.75 * t))
			for s: float in [-1.0, 1.0]:
				var along := (side * s + dir * 0.55 + Vector3.DOWN * 0.35).normalized()
				out.leaf(p, dir * reach / rows * 0.75, p + along * size, (Vector3.UP + along * 0.3).normalized(),
						crown.shade(5.0 - 0.4 * t, 0.7).darkened(0.12 * rng.randf()))


## The outward normal of a triangle (Godot's front faces wind clockwise).
static func _face(a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	return (c - a).cross(b - a).normalized()


static func _area(a: Vector3, b: Vector3, c: Vector3) -> float:
	return (b - a).cross(c - a).length() * 0.5


static func _any(rng: RandomNumberGenerator) -> Vector3:
	return Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))


## The leaf-coloured triangles of a tree, and how light falls on them.
class Crown extends RefCounted:
	var points := PackedVector3Array()
	var middle := Vector3.ZERO
	var color := Color.GREEN
	var conifer := false
	var _low := INF
	var _high := -INF
	var _weight := 0.0

	func add(a: Vector3, b: Vector3, c: Vector3) -> void:
		points.append_array([a, b, c])
		var area := FloraLeaves._area(a, b, c)
		middle += (a + b + c) / 3.0 * area
		_weight += area
		_low = minf(_low, minf(a.y, minf(b.y, c.y)))
		_high = maxf(_high, maxf(a.y, maxf(b.y, c.y)))

	func done() -> void:
		middle /= maxf(_weight, 0.001)

	## Whether leaves grow on the triangle at `i` (not under a conifer's layers).
	func leafy(i: int) -> bool:
		return not conifer or FloraLeaves._face(points[i], points[i + 1], points[i + 2]).y > -0.5

	## Dark and cool low down and underneath, light and warm at the top.
	func shade(y: float, up: float) -> Color:
		var h := clampf((y - _low) / maxf(_high - _low, 0.1), 0.0, 1.0)
		var low := Color(color.r * 0.6, color.g * 0.66, color.b * 0.75)
		var top := color.lerp(Color(minf(color.r * 1.45 + 0.05, 1.0), minf(color.g * 1.25 + 0.03, 1.0), color.b), 0.75)
		return low.lerp(top, clampf(h * 0.75 + 0.2 + up * 0.15, 0.0, 1.0))

	## Rounded over the whole crown, so leaves are lit as one mass.
	func normal(p: Vector3, face: Vector3) -> Vector3:
		if conifer:
			return (face * 0.6 + Vector3(p.x, 0.0, p.z).normalized() * 0.6 + Vector3.UP * 0.45).normalized()
		return ((p - middle).normalized() * 0.9 + face * 0.25 + Vector3.UP * 0.25).normalized()


## A mesh surface being filled.
class Surface extends RefCounted:
	var _v := PackedVector3Array()
	var _n := PackedVector3Array()
	var _c := PackedColorArray()
	var _uv := PackedVector2Array()
	## Leaves of one colour each, not darker to lighter: far off a leaf is less
	## than a pixel, and a gradient over it only sparkles.
	var one_color := false

	func put(p: Vector3, n: Vector3, c: Color, leafy: float, tip: float) -> void:
		_v.append(p)
		_n.append(n)
		_c.append(Color(c, 1.0))
		_uv.append(Vector2(leafy, tip))

	## One leaf: `side` is half its width; darker at the root, lighter at the tip.
	func leaf(root: Vector3, side: Vector3, tip: Vector3, n: Vector3, c: Color) -> void:
		var dark := c if one_color else c.darkened(0.16)
		put(root - side, n, dark, 1.0, 0.0)
		put(root + side, n, dark, 1.0, 0.0)
		put(tip, n, c if one_color else c.lightened(0.2), 1.0, 1.0)

	func finish() -> Array:
		var out := []
		out.resize(Mesh.ARRAY_MAX)
		out[Mesh.ARRAY_VERTEX] = _v
		out[Mesh.ARRAY_NORMAL] = _n
		out[Mesh.ARRAY_COLOR] = _c
		out[Mesh.ARRAY_TEX_UV] = _uv
		return out

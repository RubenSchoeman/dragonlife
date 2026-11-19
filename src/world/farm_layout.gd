class_name FarmLayout
extends RefCounted
## The yard of one farm, from its style (FarmDef) and the site's layout seed:
## a fence round the terrace with a gate in the front (local -z, facing the
## castle), a clear lane from the gate to the middle, the barn and the house
## at the back, a fenced pen per animal kind, and the well. Everything is
## packed on a 1 m grid, each piece as near its corner or edge as it fits,
## GAP m clear of the others; a seeded mirror swaps left and right. In the
## farm's own frame: origin on the terrace's top at the yard's middle, y up
## (the site's yaw not applied). The fields lie outside the yard on the
## terrain (FarmSites.plots_of). Same on every machine. Plain class.
## See docs/design/farms.md.

## Pieces keep this far inside the yard's fence (m)...
const EDGE := 1.5
## ...and this far from each other (m): paths between them.
const GAP := 2.0
## Packing grid (m).
const STEP := 1.0
## The lane from the gate to the yard's middle is the gate this much wider
## on each side (m).
const LANE_MARGIN := 0.5
## Fence: thickness (m); runs are cut into pieces at most this long (m).
const FENCE_THICK := 0.2
const FENCE_PIECE := 6.0
## A pen is at least this wide each way (m); its gate this wide (m).
const PEN_MIN := 4.0
const PEN_GATE := 2.0
## Animal spots in a pen: a grid this far apart (m), this far inside the fence.
const PEN_SPOT_STEP := 1.5
const PEN_SPOT_INSET := 0.8
## The well: side (m) and height (m).
const WELL_SIZE := 2.4
const WELL_HEIGHT := 0.9
## Open yard spots: a grid this far apart (m), this far from anything solid.
const SPOT_STEP := 3.0
const SPOT_CLEARANCE := 1.2

var def: FarmDef
var segments: Array[CastleSegment] = []
## Middle of the gate opening at ground level, and the way out (local -z).
var gate := Vector3.ZERO
var gate_out := Vector3(0.0, 0.0, -1.0)
## The clear lane from the gate to the middle (x, z).
var lane := Rect2()
var house: CastleSegment
var barn: CastleSegment
var well: CastleSegment
## Just outside the house's and the barn's doors, on the side facing the
## yard's middle (ground level).
var house_door := Vector3.ZERO
var barn_door := Vector3.ZERO
var pens: Array[FarmPen] = []
## Open yard spots for people (grid, clear of everything and outside pens).
var spots: Array[Vector3] = []
## Pieces that did not fit (a style too full for its yard; tests check).
var unplaced := PackedStringArray()

var _half := 0.0
var _placed: Array[Rect2] = []


static func build(p_def: FarmDef, layout_seed: int) -> FarmLayout:
	var l := FarmLayout.new()
	l.def = p_def
	l._build(layout_seed)
	return l


## Segments of a kind.
func of_kind(kind: StringName) -> Array[CastleSegment]:
	var out: Array[CastleSegment] = []
	for s in segments:
		if s.kind == kind:
			out.append(s)
	return out


## Whether a local point is inside any segment's boxes (grown by `margin`).
func is_solid(p: Vector3, margin: float = 0.0) -> bool:
	for s in segments:
		for b in s.boxes:
			if b.grow(margin).has_point(p):
				return true
	return false


## Every solid box (collision and checks).
func all_boxes() -> Array[AABB]:
	var out: Array[AABB] = []
	for s in segments:
		out.append_array(s.boxes)
	return out


## The pen holding animal `kind`, or null.
func pen_of(kind: StringName) -> FarmPen:
	for p in pens:
		if p.kind == kind:
			return p
	return null


func _build(layout_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = layout_seed
	var m := 1.0 if rng.randf() < 0.5 else -1.0
	_half = def.yard * 0.5
	var h := _half
	gate = Vector3(0.0, 0.0, -h)
	var lane_half := def.gate_width * 0.5 + LANE_MARGIN
	lane = Rect2(-lane_half, -h, lane_half * 2.0, h)
	_yard_fence()
	# Biggest first, each near where it belongs.
	var barn_rect := _place(Vector2(def.barn_size.x, def.barn_size.z), Vector2(m * h, h), "barn")
	if barn_rect.has_area():
		barn = _building(&"barn", barn_rect, def.barn_size.y)
		barn_door = _door(barn_rect)
	var house_rect := _place(Vector2(def.house_size.x, def.house_size.z), Vector2(-m * h, h), "house")
	if house_rect.has_area():
		house = _building(&"house", house_rect, def.house_size.y)
		house_door = _door(house_rect)
	# Pens: the front corners, then the sides, then the back.
	var prefer: Array[Vector2] = [Vector2(-m * h, -h), Vector2(m * h, -h),
			Vector2(-m * h, 0.0), Vector2(m * h, 0.0), Vector2(0.0, h)]
	var kinds: Array = def.pens.keys()
	kinds.sort_custom(func(a: Variant, b: Variant) -> bool:
		var aa := _pen_area(StringName(str(a)))
		var ab := _pen_area(StringName(str(b)))
		return aa > ab if aa != ab else str(a) < str(b))
	for i in kinds.size():
		var kind := StringName(str(kinds[i]))
		var size := _pen_size(_pen_area(kind))
		var rect := _place(size, prefer[i % prefer.size()], "pen %s" % kind)
		if rect.has_area():
			_pen(kind, int(def.pens[kinds[i]]), rect)
	var well_rect := _place(Vector2(WELL_SIZE, WELL_SIZE), Vector2(m * (lane_half + 3.0), -2.0), "well")
	if well_rect.has_area():
		well = _add(&"well", [_box(well_rect, WELL_HEIGHT)])
	_find_spots()


func _pen_area(kind: StringName) -> float:
	return int(def.pens.get(kind, 0)) * def.area_per_head(kind)


static func _pen_size(area: float) -> Vector2:
	var w := maxf(PEN_MIN, ceilf(sqrt(area)))
	return Vector2(w, maxf(PEN_MIN, ceilf(area / w)))


## The free spot for a w x d piece (either way round) nearest `prefer`, or
## an empty rect (and a note in `unplaced`).
func _place(size: Vector2, prefer: Vector2, what: String) -> Rect2:
	var best := Rect2()
	var best_d := INF
	var lo := -_half + EDGE
	var hi := _half - EDGE
	for s: Vector2 in [size, Vector2(size.y, size.x)]:
		var x := lo
		while x + s.x <= hi + 0.001:
			var z := lo
			while z + s.y <= hi + 0.001:
				var r := Rect2(x, z, s.x, s.y)
				var d := r.get_center().distance_to(prefer)
				if d < best_d and _free(r):
					best = r
					best_d = d
				z += STEP
			x += STEP
		if s.x == s.y:
			break
	if best.has_area():
		_placed.append(best)
	else:
		unplaced.append(what)
	return best


func _free(r: Rect2) -> bool:
	if r.intersects(lane):
		return false
	for p in _placed:
		if r.intersects(p.grow(GAP)):
			return false
	return true


func _box(r: Rect2, height: float, y0: float = 0.0) -> AABB:
	return AABB(Vector3(r.position.x, y0, r.position.y), Vector3(r.size.x, height, r.size.y))


func _add(kind: StringName, boxes: Array) -> CastleSegment:
	var s := CastleSegment.new()
	s.index = segments.size()
	s.kind = kind
	for b: AABB in boxes:
		s.boxes.append(b)
		s.bounds = b if s.boxes.size() == 1 else s.bounds.merge(b)
	s.health = def.health_of(kind)
	segments.append(s)
	return s


func _building(kind: StringName, r: Rect2, height: float) -> CastleSegment:
	return _add(kind, [_box(r, height)])


## Just outside the middle of the side of `r` facing the yard's middle.
static func _door(r: Rect2) -> Vector3:
	var c := r.get_center()
	var out := 0.6
	if absf(c.x) * r.size.y > absf(c.y) * r.size.x:
		var x := r.position.x - out if c.x > 0.0 else r.end.x + out
		return Vector3(x, 0.0, c.y)
	var z := r.position.y - out if c.y > 0.0 else r.end.y + out
	return Vector3(c.x, 0.0, z)


## A fence along a straight run from `a` to `b` (x, z; axis-aligned), cut
## into pieces of at most FENCE_PIECE; `gap` (x or z range along the run)
## left open, `gap_kind` filling it when not empty.
func _fence_run(a: Vector2, b: Vector2, kind: StringName, gap := Vector2.INF, gap_kind := &"") -> Array[int]:
	var out: Array[int] = []
	var along_x := absf(b.x - a.x) > absf(b.y - a.y)
	var from := minf(a.x, b.x) if along_x else minf(a.y, b.y)
	var to := maxf(a.x, b.x) if along_x else maxf(a.y, b.y)
	var spans: Array[Vector2] = []
	if gap == Vector2.INF:
		spans.append(Vector2(from, to))
	else:
		spans.append(Vector2(from, gap.x))
		spans.append(Vector2(gap.y, to))
	for span in spans:
		var n := maxi(1, ceili((span.y - span.x) / FENCE_PIECE - 0.001))
		var piece := (span.y - span.x) / n
		for i in n:
			out.append(_fence_piece(along_x, a, span.x + i * piece, piece, kind))
	if gap != Vector2.INF and gap_kind != &"":
		out.append(_fence_piece(along_x, a, gap.x, gap.y - gap.x, gap_kind))
	return out


func _fence_piece(along_x: bool, a: Vector2, start: float, length: float, kind: StringName) -> int:
	var t := FENCE_THICK
	var r := Rect2(start, a.y - t * 0.5, length, t) if along_x else Rect2(a.x - t * 0.5, start, t, length)
	return _add(kind, [_box(r, def.fence_height)]).index


func _yard_fence() -> void:
	var e := _half - FENCE_THICK * 0.5
	var gw := def.gate_width * 0.5
	_fence_run(Vector2(-e, -e), Vector2(e, -e), &"fence", Vector2(-gw, gw))
	_fence_run(Vector2(e, -e), Vector2(e, e), &"fence")
	_fence_run(Vector2(-e, e), Vector2(e, e), &"fence")
	_fence_run(Vector2(-e, -e), Vector2(-e, e), &"fence")


func _pen(kind: StringName, heads: int, r: Rect2) -> void:
	var pen := FarmPen.new()
	pen.kind = kind
	pen.heads = heads
	pen.rect = r
	var c := r.get_center()
	var g := PEN_GATE * 0.5
	# The gate goes in the side facing the yard's middle.
	var x_side := absf(c.x) * r.size.y > absf(c.y) * r.size.x
	var lo := r.position
	var hi := r.end
	var sides := [
		[Vector2(lo.x, lo.y), Vector2(hi.x, lo.y), not x_side and c.y > 0.0],  # -z side
		[Vector2(lo.x, hi.y), Vector2(hi.x, hi.y), not x_side and c.y <= 0.0],  # +z side
		[Vector2(lo.x, lo.y), Vector2(lo.x, hi.y), x_side and c.x > 0.0],  # -x side
		[Vector2(hi.x, lo.y), Vector2(hi.x, hi.y), x_side and c.x <= 0.0],  # +x side
	]
	for side: Array in sides:
		var a: Vector2 = side[0]
		var b: Vector2 = side[1]
		if side[2]:
			var mid := (a + b) * 0.5
			var along_x := absf(b.x - a.x) > absf(b.y - a.y)
			var m := mid.x if along_x else mid.y
			pen.segments.append_array(_fence_run(a, b, &"pen_fence", Vector2(m - g, m + g), &"pen_gate"))
			pen.gate = Vector3(mid.x, 0.0, mid.y)
		else:
			pen.segments.append_array(_fence_run(a, b, &"pen_fence"))
	var x := r.position.x + PEN_SPOT_INSET
	while x <= r.end.x - PEN_SPOT_INSET + 0.001:
		var z := r.position.y + PEN_SPOT_INSET
		while z <= r.end.y - PEN_SPOT_INSET + 0.001:
			pen.spots.append(Vector3(x, 0.0, z))
			z += PEN_SPOT_STEP
		x += PEN_SPOT_STEP
	pens.append(pen)


func _find_spots() -> void:
	var lo := -_half + EDGE
	var n := int((_half - EDGE) * 2.0 / SPOT_STEP)
	for i in n + 1:
		for j in n + 1:
			var p := Vector3(lo + i * SPOT_STEP, 0.5, lo + j * SPOT_STEP)
			if is_solid(p, SPOT_CLEARANCE):
				continue
			var in_pen := false
			for pen in pens:
				if pen.rect.grow(SPOT_CLEARANCE).has_point(Vector2(p.x, p.z)):
					in_pen = true
					break
			if not in_pen:
				spots.append(Vector3(p.x, 0.0, p.z))

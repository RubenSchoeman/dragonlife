class_name RoadRoute
extends RefCounted
## Routes one road over the land: A* over a CELL m grid on TerrainShape
## heights (before caves and digging). A step costs its length times
## (1 + SLOPE_COST * slope²); steps steeper than MAX_SLOPE, water deeper than
## WADE, and castle and farm yards are closed (the road's own ends are open);
## field plots cost FIELD_COST times as much. The cell path is then
## straightened (a shortcut is taken only when it costs at most SMOOTH_SLACK
## times the cells it replaces), its corners rounded, and it is laid on the
## ground every STEP m. No route within COST_CAP times the straight line →
## no road. Deterministic from its inputs, so every machine gets the same
## road (rule 2). Reads only the shape and the sites it is given, so it can
## run on a worker thread. Plain class. See docs/design/farms.md.

## Grid cell side (m).
const CELL := 8.0
## A first search on COARSE m cells (water and slope only) finds whether
## there is a way at all and the corridor (CORRIDOR coarse cells each side
## of it) the CELL m search keeps to.
const COARSE := 32.0
const CORRIDOR := 2
## Steeper steps (rise over run) are closed.
const MAX_SLOPE := 0.6
## Cost per metre is 1 + SLOPE_COST * slope²: 0.1 → 1.1, 0.3 → 1.9, 0.5 → 3.5.
const SLOPE_COST := 10.0
## Water deeper than this is closed (no bridges yet) (m).
const WADE := 0.5
## Crossing a field plot costs this many times as much.
const FIELD_COST := 4.0
## Castle and farm yards are closed, widened by this (m).
const SITE_MARGIN := 4.0
## Ground this near the road's ends (past the gate ramps) is open (the
## yards themselves are not) (m).
const END_CLEAR := 12.0
## The search is weighted A*: the guess counts this many times, so it looks
## at far fewer cells for a way a little dearer than the cheapest.
const GREED := 2.5
## The search box is the ends' box grown by PAD_RATIO of the span, at least
## PAD_MIN (m).
const PAD_MIN := 160.0
const PAD_RATIO := 0.35
## No road when the cheapest route costs more than this times the span.
const COST_CAP := 4.0
## Shortcuts are sampled every SAMPLE m and are at most MAX_SHORTCUT long.
const SAMPLE := 4.0
const MAX_SHORTCUT := 96.0
const SMOOTH_SLACK := 1.05
## Corner rounding passes (Chaikin) and the spacing of the final points (m).
const ROUND_PASSES := 2
const STEP := 6.0

const _OPEN := 1
const _CLOSED := 2
const _FIELD := 3

var shape: TerrainShape
var castles: Array[CastleSite] = []
var farms: Array[FarmSite] = []
## Ancient trees near the road: [x, z, radius] each; closed round their feet.
var trees: Array[Vector3] = []

## After `route`: cells expanded, the route's cost, and its time (ms).
var expanded := 0
var cost := 0.0
var millis := 0.0

var _cs := CELL
var _coarse := false
var _origin := Vector2.ZERO
var _w := 0
var _h := 0
## The coarse grid and its corridor (1 = the fine search may go there).
var _mask := PackedByteArray()
var _mask_origin := Vector2.ZERO
var _mask_w := 0
## Ground heights on a grid of half cells (cell centres and the midpoints
## of steps between them), filled as needed.
var _height := PackedFloat64Array()
var _hw := 0
var _state := PackedByteArray()
var _start := -1
var _goal := -1
var _ends: Array[Vector2] = []
## Per site in `castles` then `farms`: how far from its centre it reaches (m).
var _reach := PackedFloat64Array()


## `p_castles` and `p_farms`: the sites near the road (their plots laid);
## `for_road` gathers them on the calling thread.
func _init(p_shape: TerrainShape, p_castles: Array[CastleSite] = [], p_farms: Array[FarmSite] = []) -> void:
	shape = p_shape
	castles = p_castles
	farms = p_farms
	for c in castles:
		_reach.append(c.footprint * 0.5 * sqrt(2.0) + SITE_MARGIN)
	for f in farms:
		var r := f.footprint * 0.5 * sqrt(2.0) + SITE_MARGIN
		for p in f.plots:
			r = maxf(r, Vector2(p.local.x, p.local.z).length() + p.size * 0.75)
		_reach.append(r)


## A router with the sites around the road from `a` to `b` (x, z) gathered.
## Works out castles, farms and plots: call on the main thread.
static func for_road(p_shape: TerrainShape, sites: FarmSites, a: Vector3, b: Vector3,
		tree_sites: AncientTreeSites = null) -> RoadRoute:
	var box := search_box(a, b)
	var near_castles := sites.castles.touching(box, SITE_MARGIN)
	var near_farms := sites.touching(box, sites.reach() + SITE_MARGIN)
	for f in near_farms:
		sites.plots_of(f)
	var router := RoadRoute.new(p_shape, near_castles, near_farms)
	if tree_sites != null:
		var mid := box.get_center()
		var radius := box.size.length() * 0.5 + tree_sites.max_ground_reach
		for t in tree_sites.near(Vector3(mid.x, 0.0, mid.y), radius):
			router.trees.append(Vector3(t.foot.x, t.foot.z, t.shape.ground_reach + SITE_MARGIN))
	return router


## The flat box searched for the road from `a` to `b`.
static func search_box(a: Vector3, b: Vector3) -> Rect2:
	var lo := Vector2(minf(a.x, b.x), minf(a.z, b.z))
	var hi := Vector2(maxf(a.x, b.x), maxf(a.z, b.z))
	var pad := maxf(PAD_MIN, Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)) * PAD_RATIO)
	return Rect2(lo, hi - lo).grow(pad)


## The road's points from `a` to `b` on the ground (world), at most STEP m
## apart; empty when there is no route.
func route(a: Vector3, b: Vector3) -> PackedVector3Array:
	var started := Time.get_ticks_usec()
	expanded = 0
	cost = INF
	_ends = [Vector2(a.x, a.z), Vector2(b.x, b.z)]
	_mask = PackedByteArray()
	var cells := _search(a, b, COARSE)
	if not cells.is_empty():
		_mask_origin = _origin
		_mask_w = _w
		_mask.resize(_w * _h)
		for c in cells:
			var cx := c % _w
			var cz := c / _w
			for dz in range(-CORRIDOR, CORRIDOR + 1):
				for dx in range(-CORRIDOR, CORRIDOR + 1):
					var x := cx + dx
					var z := cz + dz
					if x >= 0 and z >= 0 and x < _w and z < _h:
						_mask[z * _w + x] = 1
		cells = _search(a, b, CELL)
	var out := PackedVector3Array()
	if not cells.is_empty():
		var pts: Array[Vector2] = [Vector2(a.x, a.z)]
		for i in range(1, cells.size() - 1):
			pts.append(_centre(cells[i]))
		pts.append(Vector2(b.x, b.z))
		pts = _straighten(pts)
		pts = _round(pts)
		out = _lay(pts)
		cost = 0.0
		for i in pts.size() - 1:
			cost += segment_cost(pts[i], pts[i + 1])
	millis = (Time.get_ticks_usec() - started) / 1000.0
	return out


## Cost of the straight way from `p` to `q` (x, z), sampled every SAMPLE m;
## INF when it is closed somewhere (the road's ends excepted) or costs more
## than `limit`.
func segment_cost(p: Vector2, q: Vector2, limit: float = INF) -> float:
	var length := p.distance_to(q)
	var n := maxi(ceili(length / SAMPLE), 1)
	var step := length / n
	var total := 0.0
	var prev := shape.height_at(p.x, p.y)
	for i in range(1, n + 1):
		var at := p.lerp(q, float(i) / n)
		var h := shape.height_at(at.x, at.y)
		var slope := absf(h - prev) / maxf(step, 0.001)
		prev = h
		if slope > MAX_SLOPE:
			return INF
		var state := _OPEN if i == n else _state_at(at.x, at.y, h)
		if state == _CLOSED:
			return INF
		total += step * (1.0 + SLOPE_COST * slope * slope) * (FIELD_COST if state == _FIELD else 1.0)
		if total > limit:
			return INF
	return total


## Whether (x, z) is open, closed or a field, for ground height `h`.
func _state_at(x: float, z: float, h: float) -> int:
	if TerrainShape.SEA_LEVEL - h > WADE:
		return _CLOSED
	var margin := SITE_MARGIN
	for e in _ends:
		if absf(e.x - x) <= END_CLEAR and absf(e.y - z) <= END_CLEAR:
			margin = 0.0
	var k := 0
	for c in castles:
		var reach := _reach[k]
		k += 1
		if absf(x - c.centre.x) <= reach and absf(z - c.centre.z) <= reach and c.covers(x, z, margin):
			return _CLOSED
	for t in trees:
		if (x - t.x) * (x - t.x) + (z - t.y) * (z - t.y) <= t.z * t.z:
			return _CLOSED
	var field := false
	for f in farms:
		var reach := _reach[k]
		k += 1
		if absf(x - f.centre.x) > reach or absf(z - f.centre.z) > reach:
			continue
		var local := Vector2(x - f.centre.x, z - f.centre.z).rotated(-f.yaw)
		var half := f.footprint * 0.5 + margin
		if absf(local.x) <= half and absf(local.y) <= half:
			return _CLOSED
		for p in f.plots:
			var half_plot := p.size * 0.5
			if absf(local.x - p.local.x) <= half_plot and absf(local.y - p.local.z) <= half_plot:
				field = true
	return _FIELD if field else _OPEN


# --- A* ---------------------------------------------------------------------

## A* from `a` to `b` on `cell` m cells: the cells of the way, or empty.
## The coarse search (`cell` COARSE) heeds only water and slope; the fine
## one keeps to `_mask`.
func _search(a: Vector3, b: Vector3, cell: float) -> PackedInt32Array:
	_cs = cell
	_coarse = cell != CELL
	var box := search_box(a, b)
	_origin = (box.position / _cs).floor() * _cs
	_w = ceili((box.end.x - _origin.x) / _cs) + 1
	_h = ceili((box.end.y - _origin.y) / _cs) + 1
	var n := _w * _h
	_hw = _w * 2 + 1
	_height = PackedFloat64Array()
	_height.resize(_hw * (_h * 2 + 1))
	_height.fill(NAN)
	_state = PackedByteArray()
	_state.resize(n)
	_start = _cell(a.x, a.z)
	_goal = _cell(b.x, b.z)
	_height[_half_of(_start)] = shape.height_at(a.x, a.z)
	_height[_half_of(_goal)] = shape.height_at(b.x, b.z)
	_state[_start] = _OPEN
	_state[_goal] = _OPEN
	var cap := COST_CAP * Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)) + _cs * 4.0
	var g := PackedFloat64Array()
	g.resize(n)
	g.fill(INF)
	var from := PackedInt32Array()
	from.resize(n)
	from.fill(-1)
	var done := PackedByteArray()
	done.resize(n)
	var heap := _Heap.new()
	g[_start] = 0.0
	heap.push(_start, _guess(_start) * GREED)
	while heap.size() > 0:
		var i := heap.pop()
		if done[i] == 1:
			continue
		if i == _goal:
			break
		done[i] = 1
		expanded += 1
		var ix := i % _w
		var iz := i / _w
		var hi := _height_of(i)
		for d: Vector2i in _NEIGHBOURS:
			var jx := ix + d.x
			var jz := iz + d.y
			if jx < 0 or jz < 0 or jx >= _w or jz >= _h:
				continue
			var j := jz * _w + jx
			if done[j] == 1:
				continue
			var hj := _height_of(j)
			var state := _state_of(j)
			if state == _CLOSED:
				continue
			var run := _cs * (1.4142135623730951 if d.x != 0 and d.y != 0 else 1.0)
			var step := 0.0
			if _coarse:
				var slope := absf(hj - hi) / run
				if slope > MAX_SLOPE:
					continue
				step = run * (1.0 + SLOPE_COST * slope * slope)
			else:
				# Both halves of the step, so a bank or a shore between two
				# cell centres is not missed.
				var hm := _half(ix * 2 + 1 + d.x, iz * 2 + 1 + d.y)
				if TerrainShape.SEA_LEVEL - hm > WADE:
					continue
				var s1 := absf(hm - hi) / run * 2.0
				var s2 := absf(hj - hm) / run * 2.0
				if s1 > MAX_SLOPE or s2 > MAX_SLOPE:
					continue
				step = run * (1.0 + SLOPE_COST * (s1 * s1 + s2 * s2) * 0.5) * (FIELD_COST if state == _FIELD else 1.0)
			var gj := g[i] + step
			if gj >= g[j]:
				continue
			var guess := _guess(j)
			if gj + guess > cap:
				continue
			g[j] = gj
			from[j] = i
			heap.push(j, gj + guess * GREED)
	if from[_goal] == -1 and _goal != _start:
		return PackedInt32Array()
	var path := PackedInt32Array()
	var at := _goal
	while at != -1:
		path.append(at)
		at = from[at]
	path.reverse()
	_height = PackedFloat64Array()
	_state = PackedByteArray()
	return path


const _NEIGHBOURS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]


func _cell(x: float, z: float) -> int:
	var ix := clampi(int(floor((x - _origin.x) / _cs)), 0, _w - 1)
	var iz := clampi(int(floor((z - _origin.y) / _cs)), 0, _h - 1)
	return iz * _w + ix


func _centre(i: int) -> Vector2:
	return _origin + Vector2(i % _w + 0.5, i / _w + 0.5) * _cs


func _height_of(i: int) -> float:
	return _half((i % _w) * 2 + 1, (i / _w) * 2 + 1)


## Index of cell `i`'s centre in the half-cell grid.
func _half_of(i: int) -> int:
	return ((i / _w) * 2 + 1) * _hw + (i % _w) * 2 + 1


## Ground height at half-cell grid point (hx, hz).
func _half(hx: int, hz: int) -> float:
	var k := hz * _hw + hx
	var h := _height[k]
	if is_nan(h):
		var p := _origin + Vector2(hx, hz) * (_cs * 0.5)
		h = shape.height_at(p.x, p.y)
		_height[k] = h
	return h


func _state_of(i: int) -> int:
	var s := _state[i]
	if s == 0:
		var p := _centre(i)
		if _coarse:
			s = _CLOSED if TerrainShape.SEA_LEVEL - _height_of(i) > WADE else _OPEN
		elif not _mask.is_empty() and _mask[int((p.y - _mask_origin.y) / COARSE) * _mask_w + int((p.x - _mask_origin.x) / COARSE)] == 0:
			s = _CLOSED
		else:
			s = _state_at(p.x, p.y, _height_of(i))
		_state[i] = s
	return s


## Octile distance to the goal: never more than the cost (a metre costs ≥ 1).
func _guess(i: int) -> float:
	var dx := absi(i % _w - _goal % _w)
	var dz := absi(i / _w - _goal / _w)
	return (maxi(dx, dz) + 0.41421356237309515 * mini(dx, dz)) * _cs


# --- shaping ----------------------------------------------------------------

## Takes the longest shortcut from each point that costs at most
## SMOOTH_SLACK times the way it replaces.
func _straighten(pts: Array[Vector2]) -> Array[Vector2]:
	if pts.size() <= 2:
		return pts
	var acc := PackedFloat64Array([0.0])
	for i in pts.size() - 1:
		acc.append(acc[i] + segment_cost(pts[i], pts[i + 1]))
	var out: Array[Vector2] = [pts[0]]
	var i := 0
	var last := pts.size() - 1
	while i < last:
		var next := i + 1
		var j := i + 2
		while j <= last and pts[i].distance_to(pts[j]) <= MAX_SHORTCUT:
			j += 1
		for k in range(j - 1, i + 1, -1):
			if not is_inf(segment_cost(pts[i], pts[k], (acc[k] - acc[i]) * SMOOTH_SLACK)):
				next = k
				break
		out.append(pts[next])
		i = next
	return out


## Chaikin corner cutting; the ends stay put. A corner whose cut would
## cross closed ground stays sharp.
func _round(pts: Array[Vector2]) -> Array[Vector2]:
	for pass_i in ROUND_PASSES:
		if pts.size() < 3:
			return pts
		var out: Array[Vector2] = [pts[0]]
		for i in range(1, pts.size() - 1):
			var p := pts[i - 1].lerp(pts[i], 0.75 if i > 1 else 0.5)
			var q := pts[i].lerp(pts[i + 1], 0.25 if i < pts.size() - 2 else 0.5)
			if is_inf(segment_cost(p, q)):
				out.append(pts[i])
			else:
				out.append(p)
				out.append(q)
		out.append(pts[pts.size() - 1])
		pts = out
	return pts


## Points at most STEP m apart, on the ground.
func _lay(pts: Array[Vector2]) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in pts.size() - 1:
		var p := pts[i]
		var q := pts[i + 1]
		var n := maxi(ceili(p.distance_to(q) / STEP), 1)
		for k in n:
			var at := p.lerp(q, float(k) / n)
			out.append(Vector3(at.x, shape.height_at(at.x, at.y), at.y))
	var end := pts[pts.size() - 1]
	out.append(Vector3(end.x, shape.height_at(end.x, end.y), end.y))
	return out


## A binary min-heap of (cell, key); ties go to the cell pushed first.
class _Heap:
	var _keys := PackedFloat64Array()
	var _ids := PackedInt32Array()
	var _order := PackedInt32Array()
	var _count := 0

	func size() -> int:
		return _ids.size()

	func push(id: int, key: float) -> void:
		_keys.append(key)
		_ids.append(id)
		_order.append(_count)
		_count += 1
		var i := _ids.size() - 1
		while i > 0:
			var parent := (i - 1) / 2
			if not _less(i, parent):
				break
			_swap(i, parent)
			i = parent

	func pop() -> int:
		var top := _ids[0]
		var last := _ids.size() - 1
		_swap(0, last)
		_keys.resize(last)
		_ids.resize(last)
		_order.resize(last)
		var i := 0
		while true:
			var l := i * 2 + 1
			var r := l + 1
			var best := i
			if l < last and _less(l, best):
				best = l
			if r < last and _less(r, best):
				best = r
			if best == i:
				break
			_swap(i, best)
			i = best
		return top

	func _less(i: int, j: int) -> bool:
		return _keys[i] < _keys[j] or (_keys[i] == _keys[j] and _order[i] < _order[j])

	func _swap(i: int, j: int) -> void:
		var k := _keys[i]
		_keys[i] = _keys[j]
		_keys[j] = k
		var d := _ids[i]
		_ids[i] = _ids[j]
		_ids[j] = d
		var o := _order[i]
		_order[i] = _order[j]
		_order[j] = o

class_name FarmPaths
extends RefCounted
## Ways for farmers round one farm, in its own frame (FarmLayout's): in the
## yard over its open spots (neighbours joined where the straight walk
## between them clears every fence, building and the well), out through the
## gate and down the ramp, and round the outside of the terrace to the
## fields. Worked out once per farm (`of`, cached on nothing: FarmWorkService
## keeps one per farm). Plain class. See docs/design/farms.md, "Phase 26".

## A farmer's half width (m): walks keep this clear of anything solid.
const CLEAR := 0.4
## Yard nodes this near each other (m) may be joined.
const JOIN := 4.5
## Walks are checked every this many metres.
const SAMPLE := 0.4
## Outside corners stand this far out from the terrace's edge (m).
const AROUND := 5.0
## Standing this far (m) in front of a door, a pen gate or the well.
const STAND := 1.0

var site: FarmSite
var layout: FarmLayout
## Yard nodes (local, y 0) and their neighbours (index -> Array[int]).
var nodes: Array[Vector3] = []
var links := {}
## Named places (local): "gate_in", "gate_out", "foot", "house", "barn",
## "well", "pen<i>"; each one's yard node (index) for the yard ones.
var places := {}
var place_node := {}
## Outside nodes round the terrace: the ramp's foot and four corners.
var outside: Array[Vector3] = []
var _half := 0.0
## The layout's solid boxes grown by CLEAR and its pens' rects shrunk by it,
## worked out once so `clear` need not grow them per sample.
var _solid: Array[AABB] = []
var _pens: Array[Rect2] = []


static func of(p_site: FarmSite) -> FarmPaths:
	var p := FarmPaths.new()
	p.site = p_site
	p.layout = p_site.layout()
	p._half = p_site.footprint * 0.5
	if p.layout != null:
		p._build()
	return p


## Whether a local point is in the yard (on the terrace).
func in_yard(local: Vector3) -> bool:
	return absf(local.x) <= _half and absf(local.z) <= _half


## The way (local points, the last being `to`) from `from` to `to`, both
## local. Empty when there is none.
func way(from: Vector3, to: Vector3) -> PackedVector3Array:
	var a_in := in_yard(from)
	var b_in := in_yard(to)
	var out := PackedVector3Array()
	if a_in and b_in:
		return _yard_way(from, to)
	if a_in:
		out.append_array(_yard_way(from, places["gate_in"]))
		out.append(places["gate_out"])
		out.append(places["foot"])
		out.append_array(_outside_way(places["foot"], to))
		return out
	if b_in:
		out.append_array(_outside_way(from, places["foot"]))
		out.append(places["gate_out"])
		out.append_array(_yard_way(places["gate_in"], to))
		return out
	return _outside_way(from, to)


## Whether walking straight from `a` to `b` (local, in the yard) clears
## every solid piece.
func clear(a: Vector3, b: Vector3) -> bool:
	var d := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var n := maxi(ceili(d.length() / SAMPLE), 1)
	# Only the boxes and pens the walk's own bounds touch can stop it.
	var span := Rect2(Vector2(a.x, a.z), Vector2.ZERO).expand(Vector2(b.x, b.z)).grow(0.01)
	var solid: Array[AABB] = []
	for box in _solid:
		if span.intersects(Rect2(box.position.x, box.position.z, box.size.x, box.size.z), true):
			solid.append(box)
	var pens: Array[Rect2] = []
	for r in _pens:
		if span.intersects(r, true):
			pens.append(r)
	if solid.is_empty() and pens.is_empty():
		return true
	for i in n + 1:
		var p := Vector3(a.x, 0.5, a.z) + d * (float(i) / n)
		for box in solid:
			if box.has_point(p):
				return false
		var p2 := Vector2(p.x, p.z)
		for r in pens:
			if r.has_point(p2):
				return false
	return true


func _build() -> void:
	var l := layout
	for b in l.all_boxes():
		_solid.append(b.grow(CLEAR))
	for pen in l.pens:
		_pens.append(pen.rect.grow(CLEAR))
	for s in l.spots:
		nodes.append(Vector3(s.x, 0.0, s.z))
	# The lane: from just inside the gate to the middle.
	var inward := -l.gate_out
	var gate_in := l.gate + inward * 1.5
	var lane: Array[Vector3] = [gate_in]
	var steps := maxi(floori(gate_in.distance_to(Vector3.ZERO) / 3.0), 1)
	for i in range(1, steps + 1):
		lane.append(gate_in.lerp(Vector3.ZERO, float(i) / steps))
	for p in lane:
		_add_node(Vector3(p.x, 0.0, p.z))
	var mid := Vector3.ZERO
	_place("gate_in", gate_in)
	places["gate_out"] = l.gate + l.gate_out * 1.0
	var ramp := site.ramp_size().x if site.def != null else 2.0
	places["foot"] = l.gate + l.gate_out * (ramp + 1.5)
	_place("house", _before(l.house_door, mid))
	_place("barn", _before(l.barn_door, mid))
	var wc := l.well.bounds.get_center()
	var to_mid := Vector3(mid.x - wc.x, 0.0, mid.z - wc.z).normalized()
	_place("well", Vector3(wc.x, 0.0, wc.z) + to_mid * (FarmLayout.WELL_SIZE * 0.5 + STAND + CLEAR))
	for i in l.pens.size():
		_place("pen%d" % i, _before(l.pens[i].gate, mid))
	# Links between yard nodes.
	for i in nodes.size():
		if not links.has(i):
			links[i] = []
		for j in range(i + 1, nodes.size()):
			if nodes[i].distance_to(nodes[j]) <= JOIN and clear(nodes[i], nodes[j]):
				(links[i] as Array).append(j)
				if not links.has(j):
					links[j] = []
				(links[j] as Array).append(i)
	for name: String in places:
		if in_yard(places[name]):
			place_node[name] = _nearest_node(places[name])
	var c := _half + AROUND
	outside = [places["foot"], Vector3(-c, 0.0, -c), Vector3(c, 0.0, -c), Vector3(c, 0.0, c), Vector3(-c, 0.0, c)]


## Just out from a door or gate `at`, towards the yard's middle.
func _before(at: Vector3, mid: Vector3) -> Vector3:
	var d := Vector3(mid.x - at.x, 0.0, mid.z - at.z)
	return Vector3(at.x, 0.0, at.z) + (d.normalized() * STAND if d.length() > 0.01 else Vector3.ZERO)


func _place(name: String, at: Vector3) -> void:
	places[name] = at
	_add_node(at)


func _add_node(p: Vector3) -> void:
	for n in nodes:
		if n.distance_to(p) < 0.5:
			return
	nodes.append(p)


func _nearest_node(p: Vector3) -> int:
	var best := -1
	var best_d := INF
	for i in nodes.size():
		var d := nodes[i].distance_to(Vector3(p.x, 0.0, p.z))
		if d < best_d and (d < 0.5 or clear(p, nodes[i])):
			best_d = d
			best = i
	return best


## Through the yard graph (breadth-first, then shortened by distance).
func _yard_way(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	if clear(from, to):
		out.append(to)
		return out
	var a := _nearest_node(from)
	var b := _nearest_node(to)
	if a < 0 or b < 0:
		out.append(to)
		return out
	# Dijkstra over the few dozen nodes.
	var dist := {a: 0.0}
	var prev := {}
	var open: Array[int] = [a]
	while not open.is_empty():
		var best := 0
		for i in open.size():
			if float(dist[open[i]]) < float(dist[open[best]]):
				best = i
		var u: int = open[best]
		open.remove_at(best)
		if u == b:
			break
		for v: int in links.get(u, []):
			var nd := float(dist[u]) + nodes[u].distance_to(nodes[v])
			if nd < float(dist.get(v, INF)):
				dist[v] = nd
				prev[v] = u
				if not open.has(v):
					open.append(v)
	if not dist.has(b):
		out.append(to)
		return out
	var chain: Array[int] = []
	var at := b
	while at != a:
		chain.push_front(at)
		at = prev[at]
	chain.push_front(a)
	# Skip nodes a straight walk can cut past.
	var pts: Array[Vector3] = [from]
	for i in chain:
		pts.append(nodes[i])
	pts.append(to)
	var k := 0
	while k < pts.size() - 1:
		var far := k + 1
		for m in range(pts.size() - 1, k + 1, -1):
			if clear(pts[k], pts[m]):
				far = m
				break
		out.append(pts[far])
		k = far
	return out


## Round the outside of the terrace: from `from` to `to` by the fewest
## corners whose straight walks keep off the yard.
func _outside_way(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	if _off_yard(from, to):
		out.append(to)
		return out
	# Shortest over [from] + corners + [to].
	var pts: Array[Vector3] = [from]
	pts.append_array(outside.slice(1))
	pts.append(to)
	var last := pts.size() - 1
	var dist := {0: 0.0}
	var prev := {}
	var open: Array[int] = [0]
	while not open.is_empty():
		var best := 0
		for i in open.size():
			if float(dist[open[i]]) < float(dist[open[best]]):
				best = i
		var u: int = open[best]
		open.remove_at(best)
		if u == last:
			break
		for v in pts.size():
			if v == u or not _off_yard(pts[u], pts[v]):
				continue
			var nd := float(dist[u]) + pts[u].distance_to(pts[v])
			if nd < float(dist.get(v, INF)):
				dist[v] = nd
				prev[v] = u
				if not open.has(v):
					open.append(v)
	if not dist.has(last):
		out.append(to)
		return out
	var chain: Array[int] = []
	var at := last
	while at != 0:
		chain.push_front(at)
		at = prev[at]
	for i in chain:
		out.append(pts[i])
	return out


## Whether a straight walk stays off the terrace (its square grown by 1.5 m),
## the ramp's own strip excepted.
func _off_yard(a: Vector3, b: Vector3) -> bool:
	var d := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var n := maxi(ceili(d.length() / 1.0), 1)
	var h := _half + 1.5
	for i in range(1, n):
		var p := a + d * (float(i) / n)
		if absf(p.x) < h and absf(p.z) < h:
			return false
	return true



## The middle of the well (local, y 0).
static func well_centre(p: FarmPaths) -> Vector3:
	var c := p.layout.well.bounds.get_center()
	return Vector3(c.x, 0.0, c.z)

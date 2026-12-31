class_name RoadNet
extends RefCounted
## Which roads there are: a castle has a road to each of its farms
## (FarmSites) and to its neighbour castles. Castles A and B are neighbours
## when they are at most MAX_CASTLE_ROAD apart and no third castle is nearer
## to both of them than they are to each other (the relative neighbourhood
## graph): symmetric, so a road is the same worked out from either end;
## every castle is joined to its nearest neighbour; no road runs past a
## castle in between. Worked out from the seed alone, the same on every
## machine (rule 2: never sent or saved), cached; the same RoadEdge object is
## given from both ends. Plain class. See docs/design/farms.md.

## Castles farther apart than this get no road between them (m).
const MAX_CASTLE_ROAD := 4000.0
## A road ends this far past the foot of a gate ramp (m).
const GATE_CLEAR := 3.0
## `candidates` is worked out and cached per square tile of this side (m).
const TILE := 256.0
## Every point of a farm road's search box lies within this of its castle's
## middle (m): the farthest farm (350 m) and its gate, the box's diagonal
## and its pad.
const FARM_ROAD_REACH := 1000.0
## The same for a castle road and either of its ends: its search box lies
## within √2 × span + 2 × pad.
const CASTLE_ROAD_REACH := MAX_CASTLE_ROAD * (1.415 + 2.0 * RoadRoute.PAD_RATIO) + 200.0
## From a tile's middle to its corner (m), a little over.
const TILE_HALF := TILE * 0.71

var castles: CastleSites
var farms: FarmSites
var shape: TerrainShape
## Roads go round the ancient trees' feet (null: none). Set before the first
## road is routed.
var trees: AncientTreeSites
## edge id -> RoadEdge (every road worked out so far).
var _edges := {}
## castle id -> Array[RoadEdge] (its roads, once worked out).
var _of_castle := {}
## castle id -> Array[RoadEdge] (its castle roads only).
var _castle_roads := {}
## Vector2i tile -> Array[RoadEdge] that may pass through it (`candidates`).
var _tiles := {}
## edge id -> WorkerThreadPool task routing it.
var _tasks := {}
## [edge id, RoadRoute, points] routed on a worker, waiting for `poll`.
var _done: Array = []
var _mutex := Mutex.new()


func _init(p_farms: FarmSites) -> void:
	farms = p_farms
	castles = farms.castles
	shape = castles.shape


## Every road with an end at `castle`: to its farms, then to its neighbour
## castles (nearest first).
func roads_of(castle: CastleSite) -> Array[RoadEdge]:
	if castle == null:
		return []
	if not _of_castle.has(castle.id):
		var out: Array[RoadEdge] = []
		for f in farms.farms_of(castle):
			out.append(_edge(RoadEdge.FARM, castle.id, f.id))
		out.append_array(castle_roads_of(castle))
		_of_castle[castle.id] = out
	return _of_castle[castle.id]


## Only the roads from `castle` to its neighbour castles, nearest first (its
## farms are not worked out).
func castle_roads_of(castle: CastleSite) -> Array[RoadEdge]:
	if not _castle_roads.has(castle.id):
		var out: Array[RoadEdge] = []
		for other in neighbours(castle):
			out.append(_edge(RoadEdge.CASTLE, castle.id, other.id))
		_castle_roads[castle.id] = out
	return _castle_roads[castle.id]


## The road from a farm to its castle, or null.
func road_of_farm(farm: FarmSite) -> RoadEdge:
	if farm == null:
		return null
	return _edge(RoadEdge.FARM, farm.castle_id, farm.id)


## The castles joined to `castle` by a road, nearest first.
func neighbours(castle: CastleSite) -> Array[CastleSite]:
	var out: Array[CastleSite] = []
	var near := castles.near(castle.centre, MAX_CASTLE_ROAD)
	for other in near:
		if other != castle and joined(castle, other, near):
			out.append(other)
	return out


## Whether castles `p` and `q` are neighbours. `near_p`: the castles within
## MAX_CASTLE_ROAD of `p` (worked out when empty); every castle that could
## stand between them is among them.
func joined(p: CastleSite, q: CastleSite, near_p: Array[CastleSite] = []) -> bool:
	var d := CastleSites.flat(p.centre, q.centre)
	if p == q or d > MAX_CASTLE_ROAD:
		return false
	if near_p.is_empty():
		near_p = castles.near(p.centre, MAX_CASTLE_ROAD)
	for c in near_p:
		if c == p or c == q:
			continue
		if CastleSites.flat(c.centre, p.centre) < d and CastleSites.flat(c.centre, q.centre) < d:
			return false
	return true


## The road with this id, or null when there is no such road.
func by_id(id: StringName) -> RoadEdge:
	if _edges.has(id):
		return _edges[id]
	var parts := String(id).split("|")
	if parts.size() != 2:
		return null
	for end in parts:
		var castle := castles.by_id(StringName(end))
		if castle != null:
			for r in roads_of(castle):
				if r.id == id:
					return r
	return null


## Every road whose way (once routed; its straight line until then) passes
## within `radius` of `from` (x, z), nearest first.
func near(from: Vector3, radius: float) -> Array[RoadEdge]:
	var out: Array[RoadEdge] = []
	var rect := Rect2(from.x - radius, from.z - radius, radius * 2.0, radius * 2.0)
	for r in candidates(rect):
		if distance_to(r, from) <= radius:
			out.append(r)
	out.sort_custom(func(x: RoadEdge, y: RoadEdge) -> bool: return distance_to(x, from) < distance_to(y, from))
	return out


## Every road that may pass through `rect` (x, z): its route can only lie
## in its search box (RoadRoute.search_box), routed or not. A road with no
## way is still given (callers check `has_way`). Works out castles and the
## farms near `rect`: call on the main thread.
func candidates(rect: Rect2) -> Array[RoadEdge]:
	var out: Array[RoadEdge] = []
	var seen := {}
	var lo := Vector2i(floori(rect.position.x / TILE), floori(rect.position.y / TILE))
	var hi := Vector2i(floori(rect.end.x / TILE), floori(rect.end.y / TILE))
	for tx in range(lo.x, hi.x + 1):
		for tz in range(lo.y, hi.y + 1):
			for r: RoadEdge in _tile(Vector2i(tx, tz)):
				if not seen.has(r.id) and RoadRoute.search_box(r.a_point, r.b_point).intersects(rect, true):
					seen[r.id] = true
					out.append(r)
	return out


## Does one piece of what `candidates(rect)` and asking for their routes still
## need (a castle, its farms, a farm's plots, an ancient tree: a few ms each);
## true when nothing is left and both are quick. In new land all of it at once
## takes up to 24 ms, so a caller with time asks again next frame. The result
## is the same with or without it. Call on the main thread.
func prepare(rect: Rect2) -> bool:
	var lo := Vector2i(floori(rect.position.x / TILE), floori(rect.position.y / TILE))
	var hi := Vector2i(floori(rect.end.x / TILE), floori(rect.end.y / TILE))
	for tx in range(lo.x, hi.x + 1):
		for tz in range(lo.y, hi.y + 1):
			var t := Vector2i(tx, tz)
			if not _tiles.has(t):
				if _prepare_tile(t):
					_tile(t)
				return false
	for r in candidates(rect):
		if not r.routed and not _tasks.has(r.id) and not _prepare_route(r):
			return false
	return true


func _prepare_tile(t: Vector2i) -> bool:
	var mid := _tile_middle(t)
	if not castles.prepare(mid, TILE_HALF + CASTLE_ROAD_REACH):
		return false
	for c in castles.near(mid, TILE_HALF + CASTLE_ROAD_REACH):
		if _castle_roads.has(c.id) and _of_castle.has(c.id):
			continue
		if not castles.prepare(c.centre, MAX_CASTLE_ROAD):
			return false
		if CastleSites.flat(c.centre, mid) <= TILE_HALF + FARM_ROAD_REACH and not farms.is_known(c.id):
			farms.farms_of(c)
			return false
	return true


## What RoadRoute.for_road looks up for `r`.
func _prepare_route(r: RoadEdge) -> bool:
	var box := RoadRoute.search_box(r.a_point, r.b_point)
	var mid := Vector3(box.get_center().x, 0.0, box.get_center().y)
	var reach := maxf(box.size.x, box.size.y) * 0.5 + farms.reach() + RoadRoute.SITE_MARGIN + FarmSites.FAR + 2.0 * castles.footprint
	if not castles.prepare(mid, reach):
		return false
	for c in castles.near(mid, reach * 1.415):
		if not farms.is_known(c.id):
			farms.farms_of(c)
			return false
	for f in farms.touching(box, farms.reach() + RoadRoute.SITE_MARGIN):
		if not f.plots_laid:
			farms.plots_of(f)
			return false
	return trees == null or trees.prepare(mid, box.size.length() * 0.5 + trees.max_ground_reach)


static func _tile_middle(t: Vector2i) -> Vector3:
	return Vector3((t.x + 0.5) * TILE, 0.0, (t.y + 0.5) * TILE)


func _tile(t: Vector2i) -> Array:
	if _tiles.has(t):
		return _tiles[t]
	var rect := Rect2(Vector2(t) * TILE, Vector2(TILE, TILE))
	var mid := _tile_middle(t)
	var out: Array = []
	for c in castles.near(mid, TILE_HALF + CASTLE_ROAD_REACH):
		var roads: Array[RoadEdge] = castle_roads_of(c)
		if CastleSites.flat(c.centre, mid) <= TILE_HALF + FARM_ROAD_REACH:
			roads = roads_of(c)
		for r in roads:
			if not out.has(r) and RoadRoute.search_box(r.a_point, r.b_point).intersects(rect, true):
				out.append(r)
	_tiles[t] = out
	return out


## Flat distance from `p` to a road's way when routed with a way, else to
## the straight line between its ends (m).
static func distance_to(r: RoadEdge, p: Vector3) -> float:
	if r.has_way():
		return distance_to_line(r.points, p)
	return distance_to_line(PackedVector3Array([r.a_point, r.b_point]), p)


## Flat distance from `p` to a polyline (m; INF when it has no points).
static func distance_to_line(line: PackedVector3Array, p: Vector3) -> float:
	var q := Vector2(p.x, p.z)
	if line.size() == 1:
		return q.distance_to(Vector2(line[0].x, line[0].z))
	var best := INF
	for i in line.size() - 1:
		var a := Vector2(line[i].x, line[i].z)
		var ab := Vector2(line[i + 1].x, line[i + 1].z) - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		best = minf(best, q.distance_to(a + ab * t))
	return best


## The road's way over the land, routed now on this thread when it is not
## yet (waits for a worker already routing it).
func route_of(r: RoadEdge) -> PackedVector3Array:
	if not r.routed:
		if _tasks.has(r.id):
			_finish(r.id)
			poll()
		else:
			var router := RoadRoute.for_road(shape, farms, r.a_point, r.b_point, trees)
			_take(r, router, router.route(r.a_point, r.b_point))
	return r.points


## Starts routing the road on a worker thread (nothing when it is routed or
## routing). `poll` takes the result.
func request_route(r: RoadEdge) -> void:
	if r.routed or _tasks.has(r.id):
		return
	var router := RoadRoute.for_road(shape, farms, r.a_point, r.b_point, trees)  # sites worked out here
	var id := r.id
	var a := r.a_point
	var b := r.b_point
	_tasks[id] = WorkerThreadPool.add_task(func() -> void:
		var pts := router.route(a, b)
		_mutex.lock()
		_done.append([id, router, pts])
		_mutex.unlock())


## Takes the roads routed on workers since the last call; returns them.
func poll() -> Array[RoadEdge]:
	_mutex.lock()
	var done := _done
	_done = []
	_mutex.unlock()
	var out: Array[RoadEdge] = []
	for item: Array in done:
		var id: StringName = item[0]
		_finish(id)
		var r: RoadEdge = _edges[id]
		_take(r, item[1], item[2])
		out.append(r)
	return out


## Whether a road is being routed or waits for `poll`.
func is_routing() -> bool:
	return not _tasks.is_empty() or not _done.is_empty()


## Waits for every worker (call before freeing the net).
func wait_all() -> void:
	for id: StringName in _tasks.keys():
		_finish(id)
	poll()


func _finish(id: StringName) -> void:
	if _tasks.has(id):
		WorkerThreadPool.wait_for_task_completion(_tasks[id])
		_tasks.erase(id)


func _take(r: RoadEdge, router: RoadRoute, pts: PackedVector3Array) -> void:
	r.points = pts
	r.routed = true
	r.route_ms = router.millis
	r.route_cells = router.expanded


## Where a road leaves a castle: `clear` m (GATE_CLEAR by default) past
## the foot of its gate ramp, on the ground (world).
func castle_gate(c: CastleSite, clear: float = GATE_CLEAR) -> Vector3:
	var f := CastleGround.ramp_frame(c)
	var local: Vector3 = f["out"] * (float(f["start"]) + float(f["length"]) + clear)
	return _on_ground(c.transform() * local)


## Where a road leaves a farm: `clear` m (GATE_CLEAR by default) past the
## foot of its gate ramp, on the ground (world).
func farm_gate(f: FarmSite, clear: float = GATE_CLEAR) -> Vector3:
	var local := Vector3(0.0, 0.0, -f.footprint * 0.5 - f.ramp_size().x - clear)
	return _on_ground(f.transform() * local)


func _on_ground(p: Vector3) -> Vector3:
	return Vector3(p.x, shape.height_at(p.x, p.z), p.z)


func _edge(kind: StringName, p: StringName, q: StringName) -> RoadEdge:
	var id := RoadEdge.id_of(p, q)
	if _edges.has(id):
		return _edges[id]
	var r := RoadEdge.new()
	r.id = id
	r.kind = kind
	r.a = p if String(p) < String(q) else q
	r.b = q if r.a == p else p
	r.a_point = _gate_of(r.a, GATE_CLEAR)
	r.b_point = _gate_of(r.b, GATE_CLEAR)
	r.a_foot = _gate_of(r.a, 0.0)
	r.b_foot = _gate_of(r.b, 0.0)
	_edges[id] = r
	return r


func _gate_of(site_id: StringName, clear: float) -> Vector3:
	if String(site_id).contains("/"):
		return farm_gate(farms.by_id(site_id), clear)
	return castle_gate(castles.by_id(site_id), clear)

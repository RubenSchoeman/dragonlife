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

var castles: CastleSites
var farms: FarmSites
var shape: TerrainShape
## edge id -> RoadEdge (every road worked out so far).
var _edges := {}
## castle id -> Array[RoadEdge] (its roads, once worked out).
var _of_castle := {}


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
		for other in neighbours(castle):
			out.append(_edge(RoadEdge.CASTLE, castle.id, other.id))
		_of_castle[castle.id] = out
	return _of_castle[castle.id]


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


## Every road with an end within `radius` of `from` (x, z), or passing within
## it, nearest first.
func near(from: Vector3, radius: float) -> Array[RoadEdge]:
	var found := {}
	var out: Array[RoadEdge] = []
	for c in castles.near(from, radius + MAX_CASTLE_ROAD):
		for r in roads_of(c):
			if not found.has(r.id) and distance_to(r, from) <= radius:
				found[r.id] = true
				out.append(r)
	out.sort_custom(func(x: RoadEdge, y: RoadEdge) -> bool: return distance_to(x, from) < distance_to(y, from))
	return out


## Flat distance from `p` to the straight line between a road's ends (m).
static func distance_to(r: RoadEdge, p: Vector3) -> float:
	var a := Vector2(r.a_point.x, r.a_point.z)
	var b := Vector2(r.b_point.x, r.b_point.z)
	var q := Vector2(p.x, p.z)
	var ab := b - a
	var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return q.distance_to(a + ab * t)


## Where a road leaves a castle: GATE_CLEAR m past the foot of its gate
## ramp, on the ground (world).
func castle_gate(c: CastleSite) -> Vector3:
	var f := CastleGround.ramp_frame(c)
	var local: Vector3 = f["out"] * (float(f["start"]) + float(f["length"]) + GATE_CLEAR)
	return _on_ground(c.transform() * local)


## Where a road leaves a farm: GATE_CLEAR m past the foot of its gate ramp,
## on the ground (world).
func farm_gate(f: FarmSite) -> Vector3:
	var local := Vector3(0.0, 0.0, -f.footprint * 0.5 - f.ramp_size().x - GATE_CLEAR)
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
	r.a_point = _gate_of(r.a)
	r.b_point = _gate_of(r.b)
	_edges[id] = r
	return r


func _gate_of(site_id: StringName) -> Vector3:
	if String(site_id).contains("/"):
		return farm_gate(farms.by_id(site_id))
	return castle_gate(castles.by_id(site_id))

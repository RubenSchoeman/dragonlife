class_name RoadEdge
extends RefCounted
## One road of the road net (RoadNet): between two castles, or a castle and
## one of its farms. Its ends are just past the foot of each gate ramp, on
## the ground. Worked out from the seed on every machine (never sent or
## saved). Its way over the land (`points`) is routed by RoadRoute, through
## RoadNet (`route_of`, `request_route`).
## See docs/design/farms.md.

## &"castle" (castle to castle) or &"farm" (a castle to one of its farms).
const CASTLE := &"castle"
const FARM := &"farm"
## Width of the drawn road (m): castle roads are wider than farm tracks.
const CASTLE_WIDTH := 3.4
const FARM_WIDTH := 2.6

## "<a>|<b>" with the two site ids in string order: the same from either end.
var id := &""
var kind := CASTLE
## The site ids at its two ends (a < b) and the points there (world; y on
## the ground).
var a := &""
var b := &""
var a_point := Vector3.ZERO
var b_point := Vector3.ZERO
## The foot of each end's gate ramp (world; y on the ground): the drawn road
## runs on from its ends to them.
var a_foot := Vector3.ZERO
var b_foot := Vector3.ZERO
## Its way from `a_point` to `b_point` on the ground (world), once `routed`;
## empty when routed and there is no way (`has_way` false).
var points := PackedVector3Array()
var routed := false
## Routing time (ms) and cells searched, for the console and tests.
var route_ms := 0.0
var route_cells := 0


static func id_of(p: StringName, q: StringName) -> StringName:
	return StringName("%s|%s" % [p, q]) if String(p) < String(q) else StringName("%s|%s" % [q, p])


## Straight-line length between its ends, flat (m).
func span() -> float:
	return Vector2(b_point.x - a_point.x, b_point.z - a_point.z).length()


## The end at site `site_id` (its point), or the other end with `other`.
func end_at(site_id: StringName, other: bool = false) -> Vector3:
	return a_point if (site_id == a) != other else b_point


## Width of the drawn road (m).
func width() -> float:
	return CASTLE_WIDTH if kind == CASTLE else FARM_WIDTH


## Its drawn line: from the foot of `a`'s gate ramp over its way to the foot
## of `b`'s (empty when it has no way).
func drawn_line() -> PackedVector3Array:
	if not has_way():
		return PackedVector3Array()
	var out := PackedVector3Array([a_foot])
	out.append_array(points)
	out.append(b_foot)
	return out


## Whether it is routed and has a way over the land.
func has_way() -> bool:
	return routed and points.size() >= 2


## Length of its way, flat (m); 0 until routed.
func length() -> float:
	var total := 0.0
	for i in points.size() - 1:
		total += Vector2(points[i + 1].x - points[i].x, points[i + 1].z - points[i].z).length()
	return total


func has_end(site_id: StringName) -> bool:
	return site_id == a or site_id == b


func describe() -> String:
	var way := "not routed"
	if routed:
		way = "%.0f m routed (%d points, %.1f ms)" % [length(), points.size(), route_ms] if has_way() else "no way"
	return "%s road %s, %.0f m straight, %s" % [kind, id, span(), way]

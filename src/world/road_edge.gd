class_name RoadEdge
extends RefCounted
## One road of the road net (RoadNet): between two castles, or a castle and
## one of its farms. Its ends are just past the foot of each gate ramp, on
## the ground. Worked out from the seed on every machine (never sent or
## saved). Its way over the land (`points`) is routed in Phase 24 task 2.
## See docs/design/farms.md.

## &"castle" (castle to castle) or &"farm" (a castle to one of its farms).
const CASTLE := &"castle"
const FARM := &"farm"

## "<a>|<b>" with the two site ids in string order: the same from either end.
var id := &""
var kind := CASTLE
## The site ids at its two ends (a < b) and the points there (world; y on
## the ground).
var a := &""
var b := &""
var a_point := Vector3.ZERO
var b_point := Vector3.ZERO


static func id_of(p: StringName, q: StringName) -> StringName:
	return StringName("%s|%s" % [p, q]) if String(p) < String(q) else StringName("%s|%s" % [q, p])


## Straight-line length between its ends, flat (m).
func span() -> float:
	return Vector2(b_point.x - a_point.x, b_point.z - a_point.z).length()


## The end at site `site_id` (its point), or the other end with `other`.
func end_at(site_id: StringName, other: bool = false) -> Vector3:
	return a_point if (site_id == a) != other else b_point


func has_end(site_id: StringName) -> bool:
	return site_id == a or site_id == b


func describe() -> String:
	return "%s road %s, %.0f m straight" % [kind, id, span()]

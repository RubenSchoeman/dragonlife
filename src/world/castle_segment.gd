class_name CastleSegment
extends RefCounted
## One piece of a castle that is built, hit and broken on its own: a wall
## piece, a tower, the gatehouse or the keep. In the castle's own frame
## (origin on the plinth's top at the footprint's middle, y up, the site's
## yaw not applied). Made by CastleLayout. See docs/design/castles.md.

## Index in CastleLayout.segments (the key of its health in saves and sync).
var index := 0
## &"wall", &"tower", &"gate" or &"keep".
var kind := &""
## The whole segment's bounds (the gatehouse's opening included).
var bounds := AABB()
## Solid boxes (collision and mesh); one but for the gatehouse.
var boxes: Array[AABB] = []
## Full health (from the CastleDef).
var health := 0.0
## Side of the castle it stands on (0 +z, 1 +x, 2 -z, 3 -x; -1 none: the
## keep and corner towers).
var side := -1


## Height of its top (m over the plinth).
func top() -> float:
	return bounds.end.y


## Middle of its top: where an archer stands or a dragon lands.
func top_middle() -> Vector3:
	var c := bounds.get_center()
	return Vector3(c.x, top(), c.z)

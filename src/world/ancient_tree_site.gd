class_name AncientTreeSite
extends RefCounted
## One ancient tree in the world (from `AncientTreeSites`, worked out from the
## seed; never sent or saved). See docs/design/ancient_trees.md.

var id: StringName
var cell: Vector2i
var def: AncientTreeDef
## The kind's body (shared by every tree of the kind).
var shape: AncientTreeShape
## The tree's foot: x, z of the trunk's axis, y a little under the lowest
## ground round the trunk.
var foot := Vector3.ZERO
## Turn round the trunk's axis (radians).
var yaw := 0.0
var biome: StringName


## `p` (world) in the tree's own frame.
func to_local(p: Vector3) -> Vector3:
	return (p - foot).rotated(Vector3.UP, -yaw)


## `p` (tree frame) in the world.
func to_world(p: Vector3) -> Vector3:
	return foot + p.rotated(Vector3.UP, yaw)


## Signed distance from `p` (world) to the tree: negative inside.
func sdf(p: Vector3) -> float:
	return shape.sdf(to_local(p))


## Whether `p` (world) is in the haul zone (ClimbRules.in_haul_zone).
func in_haul_zone(p: Vector3) -> bool:
	return ClimbRules.in_haul_zone(shape, to_local(p))


## Whether `p` (world) is in the tree's crown (see AncientTreeShape.in_crown).
func in_crown(p: Vector3) -> bool:
	return shape.in_crown(to_local(p))


## Height of the first wood under `p` (world), traced down the tree's SDF
## no lower than `lowest`; NAN when none. From inside the wood it is the
## first air above, within RISE.
func floor_below(p: Vector3, lowest: float) -> float:
	var at := p + Vector3.UP * 0.5
	var d := sdf(at)
	if d < 0.0:
		var up := 0.0
		while up < RISE:
			up += 0.25
			if sdf(at + Vector3.UP * up) >= 0.0:
				return at.y + up
		return NAN
	for i in TRACE_STEPS:
		if d < HIT:
			return at.y - maxf(d, 0.0)
		at.y -= maxf(d, MIN_STEP)
		if at.y <= lowest:
			return NAN
		d = sdf(at)
	return NAN


## `floor_below`: the trace stops this close to the wood (m)...
const HIT := 0.05
## ...steps at least this far (m)...
const MIN_STEP := 0.3
## ...and at most this many times.
const TRACE_STEPS := 96
## From inside the wood, air is looked for this far up (m).
const RISE := 4.0


## The wood near `p` (world) for a climber of `radius` (m): {gap: distance
## from its surface past the radius, normal: the wood's outward normal, out:
## flat direction from the trunk's axis to `p`, speed: the kind's climb
## speed}. Empty when `p` is far from the wood.
func surface_at(p: Vector3, radius: float) -> Dictionary:
	var d := sdf(p)
	if d > radius + ClimbRules.LOSE + 1.0:
		return {}
	var e := 0.2
	var n := Vector3(
			sdf(p + Vector3(e, 0, 0)) - sdf(p - Vector3(e, 0, 0)),
			sdf(p + Vector3(0, e, 0)) - sdf(p - Vector3(0, e, 0)),
			sdf(p + Vector3(0, 0, e)) - sdf(p - Vector3(0, 0, e)))
	if n.length() < 1e-5:
		return {}
	var out := Vector3(p.x - foot.x, 0.0, p.z - foot.z)
	var o := out.normalized() if out.length() > 0.01 else Vector3.FORWARD
	var local := to_local(p)
	var haul := ClimbRules.in_haul_zone(shape, local)
	var probe := {"gap": d - radius, "normal": n.normalized(), "out": o, "speed": def.climb_speed, "haul": haul}
	if haul:
		# Where a haul comes out: on the crown floor just past the trunk's
		# top, on this side; `haul_to` is from `p` to there.
		var flat := Vector2(local.x, local.z)
		var side := flat.normalized() if flat.length() > 0.01 else Vector2(1.0, 0.0)
		var spot := Vector3(side.x, 0.0, side.y) * (def.crown_trunk_radius + 2.0) + Vector3.UP * (shape.crown_floor() + radius + 0.1)
		probe["haul_to"] = to_world(spot) - p
	return probe


## The middle of the crown floor (world).
func crown_point() -> Vector3:
	return foot + Vector3(0.0, shape.crown_floor(), 0.0)


## Flat distance from the trunk's axis to `p` (world).
func flat_distance(p: Vector3) -> float:
	return Vector2(p.x - foot.x, p.z - foot.z).length()

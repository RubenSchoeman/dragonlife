class_name AncientTreeShape
extends RefCounted
## The body of one kind of ancient tree, worked out from its `AncientTreeDef`
## alone: tapered capsules (trunk, roots, branches, pillar roots) and
## ellipsoids (crown floor, leaf masses), in the tree's own frame (foot at the
## origin, y up). The same parts give the voxel mesh (baked to a
## `VoxelMeshSDF`) and `sdf()`, the formula the server's checks use; change
## both together and bump VERSION. Plain class. See docs/design/ancient_trees.md.

## Bump when the skeleton changes: baked voxel shapes are cached by it.
const VERSION := 2
## The branches of the top tier start turned this far (radians), so a
## tree does not point its first branch along +x.
const TURN := 0.37
## Roots and pillar roots reach this far under the foot (m), so a tree on
## a slope has no gap under it.
const SINK := 5.0
## Beyond the parts' bounds by more than this (m), `sdf()` returns the
## distance to the bounds without looking at the parts.
const FAR := 4.0

enum Kind { CAPSULE, ELLIPSOID }

var def: AncientTreeDef
## Each part: [Kind, a, b, r1, r2]. A capsule runs a -> b, radius r1 -> r2;
## an ellipsoid has its middle at a and half-sizes b (r1, r2 unused).
var parts: Array = []
## Bounds of all parts (tree frame).
var bounds := AABB()
## Farthest any part reaches from the trunk's axis (m).
var reach := 0.0
## Farthest a part standing on the ground (trunk, roots, pillar roots)
## reaches from the axis (m): no plants or roads inside it.
var ground_reach := 0.0

var _bounds_far := AABB()


func _init(p_def: AncientTreeDef) -> void:
	def = p_def
	_build()


## Height of the crown floor over the foot (m).
func crown_floor() -> float:
	return def.crown_height


## Signed distance from `p` (tree frame) to the tree: negative inside.
func sdf(p: Vector3) -> float:
	if not _bounds_far.has_point(p):
		return _box_distance(p, bounds)
	var d := INF
	for part: Array in parts:
		d = minf(d, part_sdf(part, p))
	return d


## Whether `p` (tree frame) is in the crown: over the crown floor's reach
## and between the floor and the top leaf mass.
func in_crown(p: Vector3) -> bool:
	if Vector2(p.x, p.z).length() > def.platform_radius + 4.0:
		return false
	return p.y >= def.crown_height - 2.0 and p.y <= def.crown_height + maxf(def.top_leaf_lift - def.top_leaf_size.y, 8.0)


## Trunk radius at height `y` over the foot (0 above the crown floor).
func trunk_radius_at(y: float) -> float:
	if y < 0.0 or y > def.crown_height:
		return 0.0
	return lerpf(def.trunk_radius, def.crown_trunk_radius, y / def.crown_height)


static func part_sdf(part: Array, p: Vector3) -> float:
	var a: Vector3 = part[1]
	if part[0] == Kind.CAPSULE:
		var ba: Vector3 = part[2] - a
		var t := clampf((p - a).dot(ba) / ba.length_squared(), 0.0, 1.0)
		return (p - (a + ba * t)).length() - lerpf(part[3], part[4], t)
	var r: Vector3 = part[2]
	var k0 := ((p - a) / r).length()
	var k1 := ((p - a) / (r * r)).length()
	return k0 * (k0 - 1.0) / maxf(k1, 1e-6)


func _build() -> void:
	var top := def.crown_height
	var floor_mid := top - def.platform_thickness
	# The trunk's rounded top ends in the middle of the crown floor: no knob,
	# and no hidden surface just under the floor, which would turn the baked
	# floor's cells "outside" and sink it by metres (the bake signs each cell
	# by its nearest triangle).
	_capsule(Vector3(0, -SINK, 0), Vector3(0, floor_mid - def.crown_trunk_radius, 0), def.trunk_radius, def.crown_trunk_radius)
	_ellipsoid(Vector3(0, floor_mid, 0), Vector3(def.platform_radius, def.platform_thickness, def.platform_radius))
	for i in def.root_count:
		var a := (i + 0.5) * TAU / maxf(def.root_count, 1) + TURN
		var foot := Vector3(cos(a), 0.0, sin(a)) * def.root_reach + Vector3(0, -SINK, 0)
		_capsule(foot, Vector3(0, def.root_height, 0), def.root_radius, def.root_radius * 1.5)
	var pillars_left := def.pillars
	for tier in def.tiers:
		var start_y := top - def.branch_drop - tier * def.tier_gap
		var length := def.branch_length * pow(def.tier_growth, tier)
		var rise := def.branch_rise * pow(def.tier_growth, tier)
		var radius := def.branch_radius * pow(def.tier_growth, tier * 0.5)
		for i in def.branch_count:
			var a := TURN + (i + tier * 0.5) * TAU / def.branch_count
			var out := Vector3(cos(a), 0.0, sin(a))
			var from := Vector3(0, start_y, 0)
			var tip := from + out * length + Vector3(0, rise, 0)
			_capsule(from, tip, radius, radius * 0.5)
			if def.leaf_size != Vector3.ZERO:
				_ellipsoid(tip + Vector3(0, def.leaf_size.y * 0.6, 0), def.leaf_size)
			if pillars_left > 0:
				pillars_left -= 1
				var mid := from.lerp(tip, 0.6)
				_capsule(Vector3(mid.x, -SINK, mid.z), mid, def.pillar_radius, def.pillar_radius * 0.8)
	if def.top_leaf_size != Vector3.ZERO:
		_ellipsoid(Vector3(0, top + def.top_leaf_lift, 0), def.top_leaf_size)
	_bounds_far = bounds.grow(FAR)
	for part: Array in parts:
		reach = maxf(reach, _part_reach(part))
		if part[0] == Kind.CAPSULE and minf((part[1] as Vector3).y, (part[2] as Vector3).y) <= 0.0:
			ground_reach = maxf(ground_reach, _part_reach(part))


func _capsule(a: Vector3, b: Vector3, r1: float, r2: float) -> void:
	parts.append([Kind.CAPSULE, a, b, r1, r2])
	var r := maxf(r1, r2)
	_grow(AABB(a.min(b) - Vector3.ONE * r, (a - b).abs() + Vector3.ONE * r * 2.0))


func _ellipsoid(c: Vector3, half: Vector3) -> void:
	parts.append([Kind.ELLIPSOID, c, half, 0.0, 0.0])
	_grow(AABB(c - half, half * 2.0))


func _grow(box: AABB) -> void:
	bounds = box if parts.size() == 1 else bounds.merge(box)


static func _part_reach(part: Array) -> float:
	var a: Vector3 = part[1]
	if part[0] == Kind.CAPSULE:
		var b: Vector3 = part[2]
		return maxf(Vector2(a.x, a.z).length(), Vector2(b.x, b.z).length()) + maxf(part[3], part[4])
	var half: Vector3 = part[2]
	return Vector2(a.x, a.z).length() + maxf(half.x, half.z)


static func _box_distance(p: Vector3, box: AABB) -> float:
	var q := (p - box.get_center()).abs() - box.size * 0.5
	return q.max(Vector3.ZERO).length() + minf(maxf(q.x, maxf(q.y, q.z)), 0.0)

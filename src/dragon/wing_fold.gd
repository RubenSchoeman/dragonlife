class_name WingFold
extends RefCounted
## The folded wing, as a big bird folds its wings after landing: a Z laid
## flat along the flank. The arm swings back along the side of the body, a
## little above its middle; the forearm folds forward against it (the elbow
## points back) to a wrist at the front of the ribcage; the hand folds back
## again along the forearm, the tip back and in over the lower back (the two
## tips nearly meet). The membrane pleats: its trailing corners (bones of
## their own) are drawn in to a narrow strip under the bones. Plain rules:
## bone rotations and positions from the rig's rest pose and the body's
## size. See docs/design/dragon.md, "Folded wings".

## Where each joint is aimed once folded, in body radii out from the spine
## (x, the right wing; the left is mirrored) and up from the leg length (y,
## the body's middle height); z as noted. The elbow: on the flank over the
## hips. The wrist: on the flank at the front of the ribcage (z: body radii
## in front of the shoulder). The tip: over the lower back by the spine at
## the root of the tail.
const ELBOW_AIM := Vector2(1.1, 0.55)
const WRIST_AIM := Vector2(1.55, 0.85)
const WRIST_AHEAD := 0.2
const TIP_AIM := Vector2(1.05, 1.25)
## Where the membrane goes from each bone once folded (its chord, +Z at
## rest; arm, forearm, hand): down, the outer layers a little outward, so
## each pleat drapes over the outside of the layer under it.
const CHORD_DIRS: Array[Vector3] = [Vector3(0.0, -1.0, 0.05), Vector3(0.15, -1.0, 0.05), Vector3(0.4, -1.0, 0.05)]
## How wide the pleated membrane is folded, against its spread chord, and
## how far along its bone each trailing corner comes to lie (elbow corner on
## the arm, wrist corner on the forearm, finger corner on the hand).
const PLEAT_WIDTH := 0.08
const PLEAT_ALONG := [0.8, 0.9, 0.6]
## The wing's size folded (the arm bone's scale): a little smaller, so the
## wrist does not reach past the chest.
const FOLDED_SCALE := 0.92
## How long a whole fold or unfold takes (s). The forearm turns more than
## half a circle (through the half-open pose) in its part of it, so much
## quicker looks like a snap.
const FOLD_SECONDS := 0.9
## Unfolding, each joint opens over its own part of the way (share of the
## whole unfold), overlapping: the shoulder lifts and spreads first, then
## the elbow opens, then the wrist opens and the membrane fans out, each
## eased in and out. Folding runs the same backwards: the membrane and wrist
## close first, then the elbow, and the shoulder draws the wing in last.
const ARM_SPAN := Vector2(0.0, 0.65)
const FORE_SPAN := Vector2(0.18, 0.83)
const HAND_SPAN := Vector2(0.35, 1.0)

## The half-open pose each joint passes through (so the wing lifts up and
## out while it opens, never swinging down past the legs): the arm raised
## out and up, the forearm forward and out, the hand still folded back along
## it, the membrane trailing down and back. Model space, the right wing.
const HALF_ARM_DIR := Vector3(0.75, 0.5, 0.45)
const HALF_FORE_DIR := Vector3(0.55, 0.15, -0.8)
const HALF_HAND_DIR := Vector3(-0.25, 0.15, 0.95)
const HALF_CHORD_DIR := Vector3(0.0, -0.6, 0.8)

## The wing bones' thickness (body radii) at the shoulder, elbow, wrist and
## tip, as DragonMeshBuilder draws them.
const BONE_RADII: Array[float] = [0.18, 0.13, 0.09, 0.03]
## Near a shared joint two bones meet by nature: their gap is not measured
## within this share of each bone's length from it.
const JOINT_SHARE := 0.35

const BONES: Array[String] = ["arm", "fore", "hand"]
const TRAILS: Array[String] = ["trail_e", "trail_w", "trail_f"]


## The folded joint positions of one wing in model space at rest scale ×
## FOLDED_SCALE: {"shoulder", "elbow", "wrist", "tip"}. Each bone keeps its
## length and points at its aim.
static func folded_points(rig: DragonRig, def: DragonDef, side: float) -> Dictionary:
	var tag := "l" if side < 0.0 else "r"
	var r := def.body_radius
	var h := def.leg_length
	var shoulder := rig.position_of(StringName("wing_%s_arm" % tag))
	var lengths := _lengths(rig, tag)
	var hips := rig.position_of(&"hips")
	var tail := rig.position_of(&"tail1")
	var elbow_aim := Vector3(side * r * ELBOW_AIM.x, h + r * ELBOW_AIM.y, hips.z)
	var elbow := shoulder + (elbow_aim - shoulder).normalized() * lengths[0]
	var wrist_aim := Vector3(side * r * WRIST_AIM.x, h + r * WRIST_AIM.y, shoulder.z - r * WRIST_AHEAD)
	var wrist := elbow + (wrist_aim - elbow).normalized() * lengths[1]
	var tip_aim := Vector3(side * r * TIP_AIM.x, h + r * TIP_AIM.y, tail.z)
	var tip := wrist + (tip_aim - wrist).normalized() * lengths[2]
	return {"shoulder": shoulder, "elbow": elbow, "wrist": wrist, "tip": tip}


## The folded local rotations [arm, forearm, hand] of one wing (`side` -1
## left, 1 right), each relative to its parent bone (the chest for the arm),
## as DragonAnimator sets them.
static func folded_rotations(rig: DragonRig, def: DragonDef, side: float) -> Array[Quaternion]:
	var tag := "l" if side < 0.0 else "r"
	var p := folded_points(rig, def, side)
	var rest := _rest_dirs(rig, tag)
	var target: Array[Vector3] = [p["elbow"] - p["shoulder"], p["wrist"] - p["elbow"], p["tip"] - p["wrist"]]
	var globals: Array[Quaternion] = []
	for i in 3:
		globals.append(frame_rotation(rest[i], Vector3.BACK, target[i], CHORD_DIRS[i] * Vector3(side, 1.0, 1.0)))
	return [globals[0], globals[0].inverse() * globals[1], globals[1].inverse() * globals[2]]


## The half-open local rotations [arm, forearm, hand] of one wing, which
## each joint passes through between spread and folded (`blend`).
static func half_rotations(rig: DragonRig, side: float) -> Array[Quaternion]:
	var tag := "l" if side < 0.0 else "r"
	var rest := _rest_dirs(rig, tag)
	var mirror := Vector3(side, 1.0, 1.0)
	var target: Array[Vector3] = [HALF_ARM_DIR * mirror, HALF_FORE_DIR * mirror, HALF_HAND_DIR * mirror]
	var globals: Array[Quaternion] = []
	for i in 3:
		globals.append(frame_rotation(rest[i], Vector3.BACK, target[i], HALF_CHORD_DIR * mirror))
	return [globals[0], globals[0].inverse() * globals[1], globals[1].inverse() * globals[2]]


## A joint's rotation `fold` of the way from `spread` (0) to `folded` (1),
## through `half`, reached at `split` (`half_split`), so it turns at one
## pace the whole way.
static func blend(spread: Quaternion, half: Quaternion, folded: Quaternion, fold: float, split: float = 0.5) -> Quaternion:
	if fold <= split:
		return spread.slerp(half, fold / split)
	return half.slerp(folded, (fold - split) / (1.0 - split))


## Where along a joint's fold its half-open pose falls: the share of the
## whole turn (spread to half-open to folded) taken by the first leg.
static func half_split(spread: Quaternion, half: Quaternion, folded: Quaternion) -> float:
	var a := spread.angle_to(half)
	var b := half.angle_to(folded)
	return clampf(a / maxf(a + b, 0.0001), 0.2, 0.8)


## The whole folded wing in model space, as DragonAnimator and DragonModel
## pose it: the joints, the pleated membrane corners and the membrane's
## corner on the hips (keys as `clearance` takes them), and "radii" (m).
static func folded_pose(rig: DragonRig, def: DragonDef, side: float) -> Dictionary:
	var tag := "l" if side < 0.0 else "r"
	var r := def.body_radius
	var locals := folded_rotations(rig, def, side)
	var g: Array[Quaternion] = [locals[0], locals[0] * locals[1], locals[0] * locals[1] * locals[2]]
	var rest := _rest_dirs(rig, tag)
	var k := FOLDED_SCALE
	var out := {"shoulder": rig.position_of(StringName("wing_%s_arm" % tag))}
	out["elbow"] = (out["shoulder"] as Vector3) + g[0] * rest[0] * k
	out["wrist"] = (out["elbow"] as Vector3) + g[1] * rest[1] * k
	out["tip"] = (out["wrist"] as Vector3) + g[2] * rest[2] * k
	var pleated := pleats(rig, side)
	var origins: Array[Vector3] = [out["shoulder"], out["elbow"], out["wrist"]]
	for i in 3:
		var bone := StringName("wing_%s_%s" % [tag, TRAILS[i]])
		out[TRAILS[i]] = origins[i] + g[i] * (pleated[bone][1] as Vector3) * k
	var hips := rig.position_of(&"hips")
	out["body_edge"] = Vector3(side * r * 0.6, hips.y + r * 0.5, hips.z)
	var radii: Array[float] = []
	for b in BONE_RADII:
		radii.append(b * r * k)
	out["radii"] = radii
	return out


## The membrane's trailing corners of one wing: bone name -> [rest local
## position, pleated local position], each relative to its parent wing bone
## (whose rest frame is the model's; its rotation turns +Z into the chord).
static func pleats(rig: DragonRig, side: float) -> Dictionary:
	var tag := "l" if side < 0.0 else "r"
	var joints: Array[Vector3] = []
	for b in BONES:
		joints.append(rig.position_of(StringName("wing_%s_%s" % [tag, b])))
	joints.append(rig.points[StringName("wing_%s_tip" % tag)])
	var out := {}
	for i in 3:
		var bone := StringName("wing_%s_%s" % [tag, TRAILS[i]])
		var rest := rig.local_position(rig.index(bone))
		var chord := Vector3(0.0, 0.0, rest.z)
		out[bone] = [rest, (joints[i + 1] - joints[i]) * float(PLEAT_ALONG[i]) + chord * PLEAT_WIDTH]
	return out


## How folded each joint is (arm, forearm, hand; 1 = folded) when the
## whole wing is `fold` of the way folded (1 = folded, 0 = spread). The
## membrane's pleats follow the hand.
static func joint_folds(fold: float) -> Vector3:
	var open := 1.0 - clampf(fold, 0.0, 1.0)
	return Vector3(1.0 - smoothstep(ARM_SPAN.x, ARM_SPAN.y, open),
			1.0 - smoothstep(FORE_SPAN.x, FORE_SPAN.y, open),
			1.0 - smoothstep(HAND_SPAN.x, HAND_SPAN.y, open))


## The rotation that turns direction `d0` onto `d1` and, round it, the
## direction `c0` (as near as it can be at right angles) onto `c1`.
static func frame_rotation(d0: Vector3, c0: Vector3, d1: Vector3, c1: Vector3) -> Quaternion:
	return (_frame(d1, c1) * _frame(d0, c0).inverse()).get_rotation_quaternion()


static func _frame(d: Vector3, c: Vector3) -> Basis:
	var x := d.normalized()
	var y := (c - x * c.dot(x)).normalized()
	return Basis(x, y, x.cross(y))


static func _rest_dirs(rig: DragonRig, tag: String) -> Array[Vector3]:
	var p: Array[Vector3] = []
	for b in BONES:
		p.append(rig.position_of(StringName("wing_%s_%s" % [tag, b])))
	p.append(rig.points[StringName("wing_%s_tip" % tag)])
	return [p[1] - p[0], p[2] - p[1], p[3] - p[2]]


static func _lengths(rig: DragonRig, tag: String) -> Array[float]:
	var out: Array[float] = []
	for d in _rest_dirs(rig, tag):
		out.append(d.length() * FOLDED_SCALE)
	return out


## How the parts of one posed wing keep apart. `p`: model points
## "shoulder", "elbow", "wrist", "tip", the membrane corners "trail_e",
## "trail_w", "trail_f" and "body_edge" (the membrane's corner on the hips).
## `radii`: the bones' thickness (m) at shoulder, elbow, wrist and tip.
## Returns {"gap": the smallest space (m) between two bones' surfaces, away
## from the joint they share (negative: they pass through each other),
## "membrane_gap": the smallest space between a bone's surface and a
## membrane panel it does not border,
## "crossings": how many times a bone passes through a membrane panel it
## does not border, or a membrane panel's edge through another panel}.
static func clearance(p: Dictionary, radii: Array[float]) -> Dictionary:
	var joints: Array[Vector3] = [p["shoulder"], p["elbow"], p["wrist"], p["tip"]]
	var gap := INF
	var gap_at := ""
	for pair: Array in [[0, 1], [1, 2], [0, 2]]:
		var a: int = pair[0]
		var b: int = pair[1]
		# Bone a runs joints[a] -> joints[a + 1]; they share a joint if b == a + 1.
		var shared := b == a + 1
		var la := joints[a].distance_to(joints[a + 1])
		var lb := joints[b].distance_to(joints[b + 1])
		for i in 13:
			var t := i / 12.0
			var pa := joints[a].lerp(joints[a + 1], t)
			var ra := lerpf(radii[a], radii[a + 1], t)
			for j in 13:
				var u := j / 12.0
				if shared and (1.0 - t) * la < JOINT_SHARE * la and u * lb < JOINT_SHARE * lb:
					continue
				var pb := joints[b].lerp(joints[b + 1], u)
				var g := pa.distance_to(pb) - ra - lerpf(radii[b], radii[b + 1], u)
				if g < gap:
					gap = g
					gap_at = "%s %.2f / %s %.2f" % [BONES[a], t, BONES[b], u]
	# Membrane panels, by the points they join (as DragonMeshBuilder).
	var panels := [["shoulder", "elbow", "trail_e"], ["shoulder", "trail_e", "body_edge"], ["elbow", "wrist", "trail_w"],
			["elbow", "trail_w", "trail_e"], ["wrist", "tip", "trail_f"], ["wrist", "trail_f", "trail_w"]]
	var bones := [["shoulder", "elbow"], ["elbow", "wrist"], ["wrist", "tip"]]
	var crossings := 0
	var where: Array[String] = []
	var skin_at := ""
	# A bone's surface against the membrane panels it does not border.
	var skin := INF
	for bi in 3:
		for panel: Array in panels:
			if panel.has(bones[bi][0]) or panel.has(bones[bi][1]):
				continue
			for i in range(1, 12):
				var t := i / 12.0
				var q := joints[bi].lerp(joints[bi + 1], t)
				var d := _point_triangle_distance(q, p[panel[0]], p[panel[1]], p[panel[2]]) - lerpf(radii[bi], radii[bi + 1], t)
				if d < skin:
					skin = d
					skin_at = "%s %.2f / %s" % [BONES[bi], t, "/".join(panel)]
	for bone: Array in bones:
		for panel: Array in panels:
			if panel.has(bone[0]) or panel.has(bone[1]):
				continue
			var a: Vector3 = p[bone[0]]
			var b: Vector3 = p[bone[1]]
			if _segment_hits_triangle(a.lerp(b, 0.05), b.lerp(a, 0.05), p[panel[0]], p[panel[1]], p[panel[2]]):
				crossings += 1
				where.append("%s-%s through %s" % [bone[0], bone[1], "/".join(panel)])
	for i in panels.size():
		for j in panels.size():
			if i == j:
				continue
			var shares := false
			for k: String in panels[i]:
				shares = shares or (panels[j] as Array).has(k)
			if shares:
				continue
			for e in 3:
				var a: Vector3 = p[panels[i][e]]
				var b: Vector3 = p[panels[i][(e + 1) % 3]]
				if _segment_hits_triangle(a, b, p[panels[j][0]], p[panels[j][1]], p[panels[j][2]]):
					crossings += 1
					where.append("%s through %s" % ["/".join(panels[i]), "/".join(panels[j])])
	return {"gap": gap, "gap_at": gap_at, "membrane_gap": skin, "membrane_at": skin_at, "crossings": crossings, "where": where}


## How far `q` is from the triangle t0 t1 t2.
static func _point_triangle_distance(q: Vector3, t0: Vector3, t1: Vector3, t2: Vector3) -> float:
	var n := (t1 - t0).cross(t2 - t0)
	if n.length_squared() > 0.0:
		n = n.normalized()
		var on := q - n * (q - t0).dot(n)
		# Inside the triangle: the distance to its plane.
		var c0 := (t1 - t0).cross(on - t0).dot(n)
		var c1 := (t2 - t1).cross(on - t1).dot(n)
		var c2 := (t0 - t2).cross(on - t2).dot(n)
		if (c0 >= 0.0 and c1 >= 0.0 and c2 >= 0.0) or (c0 <= 0.0 and c1 <= 0.0 and c2 <= 0.0):
			return q.distance_to(on)
	var best := INF
	for e: Array in [[t0, t1], [t1, t2], [t2, t0]]:
		best = minf(best, q.distance_to(Geometry3D.get_closest_point_to_segment(q, e[0], e[1])))
	return best


## Whether the segment a-b passes through the triangle t0 t1 t2.
static func _segment_hits_triangle(a: Vector3, b: Vector3, t0: Vector3, t1: Vector3, t2: Vector3) -> bool:
	var hit: Variant = Geometry3D.segment_intersects_triangle(a, b, t0, t1, t2)
	return hit != null

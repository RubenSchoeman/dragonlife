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
const ELBOW_AIM := Vector2(1.3, 0.6)
const WRIST_AIM := Vector2(1.45, 0.72)
const WRIST_AHEAD := 0.2
const TIP_AIM := Vector2(0.2, 1.15)
## Where the membrane goes from each bone once folded (its chord, +Z at
## rest): down against the flank, a little in and back.
const CHORD_DIR := Vector3(-0.25, -1.0, 0.1)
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
	var chord := CHORD_DIR * Vector3(side, 1.0, 1.0)
	var globals: Array[Quaternion] = []
	for i in 3:
		globals.append(frame_rotation(rest[i], Vector3.BACK, target[i], chord))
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

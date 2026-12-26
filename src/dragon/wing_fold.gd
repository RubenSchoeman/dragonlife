class_name WingFold
extends RefCounted
## The folded wing on the ground, like a bat's or a bird's: the arm runs back
## and a little out from the shoulder, the forearm folds forward along the
## flank, the finger folds back again with the tip back and up over the
## hips, and the membrane lies along the upper flank. Plain
## rules: bone rotations from the rig's rest pose. See docs/design/dragon.md,
## "Folded wings".

## Where each bone points once folded (model space, the right wing; the left
## is mirrored): arm (shoulder to elbow), forearm (elbow to wrist), finger
## (wrist to tip). +Z is back, +Y up, +X out to the right.
const ARM_DIR := Vector3(0.2, 0.2, 0.96)
const FORE_DIR := Vector3(0.0, -0.1, -1.0)
const HAND_DIR := Vector3(-0.02, 0.2, 0.98)
## Where the membrane goes from the bones once folded (its chord, +Z at
## rest): down, back and in, so all but a strip along the upper flank lies
## inside the body (one flat sheet cannot gather up like a bat's).
const CHORD_DIR := Vector3(-0.68, -0.45, 0.58)
## The whole wing is drawn a little smaller folded (the arm bone's scale),
## so the draped membrane ends above the knees.
const FOLDED_SCALE := 0.75
## How long a whole fold or unfold takes (s). The forearm turns about half a
## circle in its part of it, so much quicker looks like a snap.
const FOLD_SECONDS := 0.7
## Unfolding, each joint opens over its own part of the way (share of the
## whole unfold): the shoulder first, then the elbow, then the finger, each
## eased in and out. Folding runs the same backwards: the finger closes
## first and the shoulder last.
const ARM_SPAN := Vector2(0.0, 0.6)
const FORE_SPAN := Vector2(0.2, 0.8)
const HAND_SPAN := Vector2(0.4, 1.0)


## The folded local rotations [arm, forearm, finger] of one wing (`side` -1
## left, 1 right), each relative to its parent bone (the chest for the arm),
## as DragonAnimator sets them.
static func folded_rotations(rig: DragonRig, side: float) -> Array[Quaternion]:
	var tag := "l" if side < 0.0 else "r"
	var shoulder := rig.position_of(StringName("wing_%s_arm" % tag))
	var elbow := rig.position_of(StringName("wing_%s_fore" % tag))
	var wrist := rig.position_of(StringName("wing_%s_hand" % tag))
	var tip: Vector3 = rig.points[StringName("wing_%s_tip" % tag)]
	var mirror := Vector3(side, 1.0, 1.0)
	var rest: Array[Vector3] = [elbow - shoulder, wrist - elbow, tip - wrist]
	var target: Array[Vector3] = [ARM_DIR * mirror, FORE_DIR * mirror, HAND_DIR * mirror]
	var chord := CHORD_DIR * mirror
	var globals: Array[Quaternion] = []
	for i in 3:
		globals.append(frame_rotation(rest[i], Vector3.BACK, target[i], chord))
	return [globals[0], globals[0].inverse() * globals[1], globals[1].inverse() * globals[2]]


## How folded each joint is (arm, forearm, finger; 1 = folded) when the
## whole wing is `fold` of the way folded (1 = folded, 0 = spread).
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

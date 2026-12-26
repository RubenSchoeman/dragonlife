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


## The rotation that turns direction `d0` onto `d1` and, round it, the
## direction `c0` (as near as it can be at right angles) onto `c1`.
static func frame_rotation(d0: Vector3, c0: Vector3, d1: Vector3, c1: Vector3) -> Quaternion:
	return (_frame(d1, c1) * _frame(d0, c0).inverse()).get_rotation_quaternion()


static func _frame(d: Vector3, c: Vector3) -> Basis:
	var x := d.normalized()
	var y := (c - x * c.dot(x)).normalized()
	return Basis(x, y, x.cross(y))

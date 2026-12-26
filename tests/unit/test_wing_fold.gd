extends GutTest

var rig := DragonRig.new(DragonDef.new())


## Model-space direction of each wing bone (arm, forearm, finger) and of the
## membrane's chord under the given local rotations.
func _globals(locals: Array[Quaternion]) -> Array[Quaternion]:
	var g0 := locals[0]
	var g1 := g0 * locals[1]
	return [g0, g1, g1 * locals[2]]


func _rest_dirs(tag: String) -> Array[Vector3]:
	var shoulder := rig.position_of(StringName("wing_%s_arm" % tag))
	var elbow := rig.position_of(StringName("wing_%s_fore" % tag))
	var wrist := rig.position_of(StringName("wing_%s_hand" % tag))
	var tip: Vector3 = rig.points[StringName("wing_%s_tip" % tag)]
	return [(elbow - shoulder).normalized(), (wrist - elbow).normalized(), (tip - wrist).normalized()]


func test_folded_bones_point_where_the_fold_says() -> void:
	var g := _globals(WingFold.folded_rotations(rig, 1.0))
	var rest := _rest_dirs("r")
	var want: Array[Vector3] = [WingFold.ARM_DIR, WingFold.FORE_DIR, WingFold.HAND_DIR]
	for i in 3:
		assert_almost_eq((g[i] * rest[i]).dot(want[i].normalized()), 1.0, 0.0001, "bone %d direction" % i)


func test_arm_back_forearm_forward_finger_back_and_up() -> void:
	var g := _globals(WingFold.folded_rotations(rig, 1.0))
	var rest := _rest_dirs("r")
	assert_gt((g[0] * rest[0]).z, 0.8, "the arm runs back")
	assert_lt((g[1] * rest[1]).z, -0.8, "the forearm folds forward")
	assert_gt((g[2] * rest[2]).z, 0.8, "the finger folds back again")
	assert_gt((g[2] * rest[2]).y, 0.0, "the tip rises over the hips")


func test_membrane_turns_down_and_in() -> void:
	var g := _globals(WingFold.folded_rotations(rig, 1.0))
	for i in 3:
		var chord := g[i] * Vector3.BACK
		assert_lt(chord.y, -0.2, "bone %d's membrane hangs down" % i)
		assert_lt(chord.x, 0.0, "bone %d's membrane turns in towards the body (right wing)" % i)


func test_left_wing_mirrors_the_right() -> void:
	var gl := _globals(WingFold.folded_rotations(rig, -1.0))
	var gr := _globals(WingFold.folded_rotations(rig, 1.0))
	var rl := _rest_dirs("l")
	var rr := _rest_dirs("r")
	var mirror := Vector3(-1.0, 1.0, 1.0)
	for i in 3:
		assert_almost_eq((gl[i] * rl[i]).distance_to((gr[i] * rr[i]) * mirror), 0.0, 0.0001, "bone %d mirrored" % i)


func test_frame_rotation_maps_both_directions() -> void:
	var q := WingFold.frame_rotation(Vector3.RIGHT, Vector3.BACK, Vector3.UP, Vector3.LEFT)
	assert_almost_eq((q * Vector3.RIGHT).distance_to(Vector3.UP), 0.0, 0.0001)
	assert_almost_eq((q * Vector3.BACK).distance_to(Vector3.LEFT), 0.0, 0.0001)
	assert_almost_eq(q.length(), 1.0, 0.0001, "a pure rotation")


func test_same_fold_for_every_species() -> void:
	# Rest directions are the rig's own, so a species' proportions do not bend the fold.
	for d: DragonDef in ContentRegistry.all("dragons"):
		var other := DragonRig.new(d)
		var g := _globals(WingFold.folded_rotations(other, 1.0))
		var tip: Vector3 = other.points[&"wing_r_tip"]
		var finger := (tip - other.position_of(&"wing_r_hand")).normalized()
		assert_almost_eq((g[2] * finger).dot(WingFold.HAND_DIR.normalized()), 1.0, 0.0001, "%s finger" % d.id)


func test_joints_fold_fully_and_spread_fully() -> void:
	assert_eq(WingFold.joint_folds(1.0), Vector3.ONE, "folded")
	assert_eq(WingFold.joint_folds(0.0), Vector3.ZERO, "spread")


func test_unfolding_opens_shoulder_then_elbow_then_finger() -> void:
	# A quarter of the way open: the shoulder is well on, the finger not yet.
	var j := WingFold.joint_folds(0.75)
	assert_lt(j.x, j.y, "the shoulder opens before the elbow")
	assert_lt(j.y, j.z, "the elbow before the finger")
	assert_eq(j.z, 1.0, "the finger still folded")
	# Three quarters open: the shoulder is done, the finger still going.
	j = WingFold.joint_folds(0.25)
	assert_eq(j.x, 0.0, "the shoulder fully open")
	assert_gt(j.z, 0.0, "the finger still opening")


func test_joints_move_smoothly() -> void:
	# No jumps: over 100 steps no joint moves more than a small step, and
	# each only ever opens as the wing opens.
	var last := WingFold.joint_folds(1.0)
	var biggest := 0.0
	for i in range(1, 101):
		var j := WingFold.joint_folds(1.0 - i / 100.0)
		for k in 3:
			assert_true(j[k] <= last[k] + 0.000001, "joint %d only opens" % k)
			biggest = maxf(biggest, last[k] - j[k])
		last = j
	assert_lt(biggest, 0.03, "no joint jumps (biggest step %.3f)" % biggest)


func test_animator_unfolds_over_time_in_order() -> void:
	var anim := DragonAnimator.new(DragonDef.new())
	anim.update(1.0)
	anim.mode = DragonMode.AIR
	var saw_order := false
	var t := 0.0
	while t < WingFold.FOLD_SECONDS + 0.1:
		anim.update(1.0 / 60.0)
		t += 1.0 / 60.0
		var j := anim.wing_joint_folds()
		if j.x < 0.5 and j.z > 0.9:
			saw_order = true
		if t < WingFold.FOLD_SECONDS * 0.5:
			assert_gt(j.z, 0.0, "not open at once (%.2f s)" % t)
	assert_true(saw_order, "the shoulder half open while the finger is still folded")
	assert_eq(anim.wing_joint_folds(), Vector3.ZERO, "open after FOLD_SECONDS")

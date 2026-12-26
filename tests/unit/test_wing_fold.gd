extends GutTest

var def := DragonDef.new()
var rig := DragonRig.new(def)


## Model-space rotation of each wing bone (arm, forearm, hand) from locals.
func _globals(locals: Array[Quaternion]) -> Array[Quaternion]:
	var g0 := locals[0]
	var g1 := g0 * locals[1]
	return [g0, g1, g1 * locals[2]]


func _rest(tag: String) -> Array[Vector3]:
	var p: Array[Vector3] = [rig.position_of(StringName("wing_%s_arm" % tag)), rig.position_of(StringName("wing_%s_fore" % tag)),
			rig.position_of(StringName("wing_%s_hand" % tag)), rig.points[StringName("wing_%s_tip" % tag)]]
	return [p[1] - p[0], p[2] - p[1], p[3] - p[2]]


func test_rotations_put_the_bones_on_the_folded_points() -> void:
	var p := WingFold.folded_points(rig, def, 1.0)
	var g := _globals(WingFold.folded_rotations(rig, def, 1.0))
	var rest := _rest("r")
	var at := p["shoulder"] as Vector3
	var names: Array[String] = ["elbow", "wrist", "tip"]
	for i in 3:
		at += g[i] * rest[i] * WingFold.FOLDED_SCALE
		assert_almost_eq(at.distance_to(p[names[i]]), 0.0, 0.001, names[i])


func test_folds_in_a_z_along_the_flank() -> void:
	var p := WingFold.folded_points(rig, def, 1.0)
	var r := def.body_radius
	var hips := rig.position_of(&"hips")
	var chest := rig.position_of(&"chest")
	assert_gt((p["elbow"] as Vector3).z, (p["shoulder"] as Vector3).z, "the arm swings back")
	assert_lt((p["wrist"] as Vector3).z, (p["elbow"] as Vector3).z, "the forearm folds forward (the elbow points back)")
	assert_gt((p["tip"] as Vector3).z, (p["wrist"] as Vector3).z, "the hand folds back again")
	assert_gt((p["elbow"] as Vector3).z, hips.z - r, "the elbow back by the hips")
	assert_lt((p["wrist"] as Vector3).z, chest.z + r, "the wrist at the front of the ribcage")
	for j: String in ["elbow", "wrist"]:
		var q: Vector3 = p[j]
		assert_between(q.x, r * 0.85, r * 1.7, "%s against the flank" % j)
		assert_between(q.y, def.leg_length, def.leg_length + r, "%s a little above the body's middle" % j)
	assert_lt(absf((p["tip"] as Vector3).x), r * 1.3, "the tip over the hips' outer edge")
	assert_gt((p["tip"] as Vector3).z, hips.z, "the tip over the lower back")


func test_membrane_hangs_down_the_outer_layers_draping_outward() -> void:
	var g := _globals(WingFold.folded_rotations(rig, def, 1.0))
	var last_out := -INF
	for i in 3:
		var chord := g[i] * Vector3.BACK
		assert_lt(chord.y, -0.8, "bone %d's membrane hangs down" % i)
		assert_gt(chord.x, last_out, "bone %d's membrane leans further out than the layer under it" % i)
		last_out = chord.x


func test_membrane_pleats_close_to_the_bones() -> void:
	var pleats := WingFold.pleats(rig, 1.0)
	assert_eq(pleats.size(), 3)
	var chord := def.wing_length * 0.36
	var dirs := _rest("r")
	var names: Array[StringName] = [&"wing_r_trail_e", &"wing_r_trail_w", &"wing_r_trail_f"]
	for i in 3:
		var rest: Vector3 = pleats[names[i]][0]
		var pleated: Vector3 = pleats[names[i]][1]
		var d := dirs[i].normalized()
		var off_rest := (rest - d * rest.dot(d)).length()
		var off_pleated := (pleated - d * pleated.dot(d)).length()
		assert_gt(off_rest, chord * 0.6, "%s spreads a chord off its bone" % names[i])
		assert_lt(off_pleated, off_rest * 0.2, "%s draws in to a narrow pleat" % names[i])


func test_left_wing_mirrors_the_right() -> void:
	var l := WingFold.folded_points(rig, def, -1.0)
	var r := WingFold.folded_points(rig, def, 1.0)
	for k: String in ["elbow", "wrist", "tip"]:
		assert_almost_eq((l[k] as Vector3).distance_to((r[k] as Vector3) * Vector3(-1.0, 1.0, 1.0)), 0.0, 0.0001, k)


func test_frame_rotation_maps_both_directions() -> void:
	var q := WingFold.frame_rotation(Vector3.RIGHT, Vector3.BACK, Vector3.UP, Vector3.LEFT)
	assert_almost_eq((q * Vector3.RIGHT).distance_to(Vector3.UP), 0.0, 0.0001)
	assert_almost_eq((q * Vector3.BACK).distance_to(Vector3.LEFT), 0.0, 0.0001)
	assert_almost_eq(q.length(), 1.0, 0.0001, "a pure rotation")


func test_every_species_folds_in_a_z() -> void:
	for species: DragonDef in ContentRegistry.all("dragons"):
		for stage: StringName in [&"hatchling", &"adult"]:
			var d := GrowthRules.grown_def(species, GrowthRules.by_id(stage))
			var p := WingFold.folded_points(DragonRig.new(d), d, 1.0)
			var ok: bool = (p["elbow"] as Vector3).z > (p["shoulder"] as Vector3).z and (p["wrist"] as Vector3).z < (p["elbow"] as Vector3).z \
					and (p["tip"] as Vector3).z > (p["wrist"] as Vector3).z
			assert_true(ok, "%s %s" % [species.id, stage])


func test_half_open_pose_lifts_the_arm_up_and_out() -> void:
	var g := _globals(WingFold.half_rotations(rig, 1.0))
	var rest := _rest("r")
	var arm := g[0] * rest[0]
	assert_gt(arm.y, 0.0, "the arm lifts")
	assert_gt(arm.x, 0.0, "and spreads out")
	assert_lt((g[1] * rest[1]).z, 0.0, "the forearm swings forward and out")


func test_blend_passes_the_half_pose_at_its_split() -> void:
	var a := Quaternion.IDENTITY
	var h := Quaternion(Vector3.UP, 1.0)
	var f := Quaternion(Vector3.UP, 3.0)
	var split := WingFold.half_split(a, h, f)
	assert_almost_eq(split, 1.0 / 3.0, 0.001, "a third of the turn is the first leg")
	assert_true(WingFold.blend(a, h, f, split, split).is_equal_approx(h))
	assert_true(WingFold.blend(a, h, f, 0.0, split).is_equal_approx(a))
	assert_true(WingFold.blend(a, h, f, 1.0, split).is_equal_approx(f))


func test_joints_fold_fully_and_spread_fully() -> void:
	assert_eq(WingFold.joint_folds(1.0), Vector3.ONE, "folded")
	assert_eq(WingFold.joint_folds(0.0), Vector3.ZERO, "spread")


func test_unfolding_lifts_the_shoulder_then_the_elbow_then_the_wrist() -> void:
	var j := WingFold.joint_folds(0.75)
	assert_lt(j.x, j.y, "the shoulder opens before the elbow")
	assert_lt(j.y, j.z, "the elbow before the wrist")
	j = WingFold.joint_folds(0.5)
	assert_true(j.x < 1.0 and j.y < 1.0 and j.z < 1.0, "halfway every joint is moving (they overlap)")


func test_joints_move_smoothly() -> void:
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
	assert_lt(anim.positions[&"wing_r_trail_w"].z, 0.5, "folded: the membrane pleated")
	anim.mode = DragonMode.AIR
	var saw_order := false
	var t := 0.0
	while t < WingFold.FOLD_SECONDS + 0.1:
		anim.update(1.0 / 60.0)
		t += 1.0 / 60.0
		var j := anim.wing_joint_folds()
		if j.x < 0.5 and j.z > 0.9:
			saw_order = true
	assert_true(saw_order, "the shoulder half open while the wrist is still folded")
	assert_eq(anim.wing_joint_folds(), Vector3.ZERO, "open after FOLD_SECONDS")
	assert_gt(anim.positions[&"wing_r_trail_w"].z, 1.5, "open: the membrane fanned out")


func test_folded_layers_never_touch_on_any_species_or_stage() -> void:
	for species: DragonDef in ContentRegistry.all("dragons"):
		for stage in GrowthRules.stages():
			if stage.id == &"egg":
				continue
			var d := GrowthRules.grown_def(species, stage)
			var r := d.body_radius
			for side: float in [-1.0, 1.0]:
				var p := WingFold.folded_pose(DragonRig.new(d), d, side)
				var c := WingFold.clearance(p, p["radii"])
				var label := "%s %s %s" % [species.id, stage.id, "left" if side < 0.0 else "right"]
				assert_gt(c["gap"], r * 0.03, "%s: bones in layers apart (%s)" % [label, c["gap_at"]])
				assert_gt(c["membrane_gap"], r * 0.03, "%s: no bone on a pleat (%s)" % [label, c["membrane_at"]])
				assert_eq(c["crossings"], 0, "%s: nothing passes through (%s)" % [label, c["where"]])


func test_layers_stack_arm_forearm_hand_outwards() -> void:
	var p := WingFold.folded_pose(rig, def, 1.0)
	# Halfway along the folded wing, where all three lie side by side.
	var z := ((p["elbow"] as Vector3).z + (p["wrist"] as Vector3).z) * 0.5
	var at := func(a: String, b: String) -> Vector3:
		var pa: Vector3 = p[a]
		var pb: Vector3 = p[b]
		return pa.lerp(pb, clampf((z - pa.z) / (pb.z - pa.z), 0.0, 1.0))
	var arm: Vector3 = at.call("shoulder", "elbow")
	var fore: Vector3 = at.call("elbow", "wrist")
	var hand: Vector3 = at.call("wrist", "tip")
	assert_lt(arm.x, fore.x, "the forearm outside the arm")
	assert_lt(fore.x, hand.x, "the hand outside the forearm")
	assert_lt(fore.y, hand.y, "the hand above the forearm")


func test_clearance_finds_bones_through_each_other() -> void:
	var p := WingFold.folded_pose(rig, def, 1.0)
	# Swing the hand in through the arm: the old fold's fault.
	p["tip"] = (p["shoulder"] as Vector3).lerp(p["elbow"], 0.5) * Vector3(0.6, 1.0, 1.0) + Vector3(0.0, 0.0, 1.5)
	var c := WingFold.clearance(p, p["radii"])
	assert_true(c["gap"] < 0.0 or c["crossings"] > 0, "found (gap %.3f, %d crossings)" % [c["gap"], c["crossings"]])

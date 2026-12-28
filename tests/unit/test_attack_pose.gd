extends GutTest
## AttackPose (the strike curve) and the animator's strikes, lunge, hit-stop
## and flinch (docs/design/attack_anims.md).

const STEP := 1.0 / 60.0
const BITE := AttackPose.Kind.BITE
const CLAW := AttackPose.Kind.CLAW
const TAIL := AttackPose.Kind.TAIL

var anim: DragonAnimator


func before_each() -> void:
	anim = DragonAnimator.new()
	run_for(0.5)


func run_for(seconds: float) -> void:
	for i in roundi(seconds / STEP):
		anim.update(STEP)


func test_weights_at_the_phase_edges() -> void:
	for kind in [BITE, CLAW, TAIL]:
		assert_eq(AttackPose.weights(kind, 0.0), Vector2.ZERO, "rest at the start")
		assert_almost_eq(AttackPose.weights(kind, AttackPose.wind(kind)), Vector2(1.0, 0.0), Vector2.ONE * 0.001, "cocked at the wind-up's end")
		assert_almost_eq(AttackPose.weights(kind, AttackPose.contact(kind)), Vector2(0.0, 1.0), Vector2.ONE * 0.001, "through at contact")
		assert_eq(AttackPose.weights(kind, AttackPose.seconds(kind)), Vector2.ZERO, "rest at the end")
		assert_eq(AttackPose.weights(kind, -0.1), Vector2.ZERO)


func test_the_curve_has_no_jumps() -> void:
	for kind in [BITE, CLAW, TAIL]:
		var last := AttackPose.weights(kind, 0.0)
		var t := 0.0
		while t <= AttackPose.seconds(kind) + 0.01:
			var w := AttackPose.weights(kind, t)
			assert_lt((w - last).length(), 0.2, "kind %d at %.3f s" % [kind, t])
			last = w
			t += 0.002


func test_the_snap_speeds_up_into_contact() -> void:
	var hit := AttackPose.contact(CLAW)
	var wind := AttackPose.wind(CLAW)
	var early := AttackPose.weights(CLAW, wind + 0.01).y - AttackPose.weights(CLAW, wind).y
	var late := AttackPose.weights(CLAW, hit).y - AttackPose.weights(CLAW, hit - 0.01).y
	assert_gt(late, early * 3.0)


func test_the_jaw_opens_in_the_wind_up_and_shuts_at_contact() -> void:
	assert_eq(AttackPose.bite_jaw(0.0), 0.0)
	assert_almost_eq(AttackPose.bite_jaw(AttackPose.BITE_WIND), AttackPose.BITE_JAW, 0.001)
	assert_eq(AttackPose.bite_jaw(AttackPose.BITE_CONTACT), 0.0)


func test_a_bite_rears_back_then_lunges_past_contact() -> void:
	anim.biting = true
	run_for(AttackPose.BITE_WIND)
	assert_gt(anim.body_shift.z, 0.05, "leans back in the wind-up")
	var head_up := (anim.rotations[&"head"] as Quaternion).get_euler().x
	run_for(AttackPose.BITE_CONTACT - AttackPose.BITE_WIND)
	assert_lt(anim.body_shift.z, -0.25, "lunges forward at contact")
	assert_lt((anim.rotations[&"head"] as Quaternion).get_euler().x, head_up - 0.5, "the head drives down")
	anim.biting = false
	run_for(AttackPose.BITE_SECONDS)
	assert_almost_eq(anim.body_shift.z, 0.0, 0.001, "back at rest")
	assert_eq(anim.bite_time(), -1.0)


func test_a_bite_runs_its_course_after_the_flag_drops() -> void:
	anim.biting = true
	anim.update(STEP)
	anim.biting = false
	run_for(AttackPose.BITE_CONTACT - STEP)
	assert_lt(anim.body_shift.z, -0.2)


func test_claw_swipes_alternate_sides() -> void:
	var sides := []
	for i in 3:
		anim.clawing = true
		run_for(AttackPose.CLAW_CONTACT)
		sides.append(anim.claw_side)
		var leg := &"leg_fr_upper" if anim.claw_side > 0.0 else &"leg_fl_upper"
		assert_gt((anim.rotations[leg] as Quaternion).get_angle(), 0.15, "the striking leg is swung")
		anim.clawing = false
		run_for(AttackPose.CLAW_SECONDS)
	assert_eq(sides, [1.0, -1.0, 1.0], "right, left, right")


func test_a_claw_turns_the_chest_into_the_swipe() -> void:
	anim.clawing = true
	run_for(AttackPose.CLAW_WIND)
	var cocked := (anim.rotations[&"chest"] as Quaternion).get_euler().y
	run_for(AttackPose.CLAW_CONTACT - AttackPose.CLAW_WIND)
	var through := (anim.rotations[&"chest"] as Quaternion).get_euler().y
	# The right paw sweeps to the left: the chest turns left (+yaw).
	assert_lt(cocked, -0.1)
	assert_gt(through, 0.2)


func test_tail_sweeps_cock_to_one_side_then_whip_across() -> void:
	var sides := []
	for i in 3:
		anim.tailing = true
		run_for(AttackPose.TAIL_WIND)
		var side := anim.tail_side
		sides.append(side)
		var cocked := (anim.rotations[&"tail5"] as Quaternion).get_euler().y * side
		var head := (anim.rotations[&"head"] as Quaternion).get_euler().y * side
		run_for(AttackPose.TAIL_CONTACT - AttackPose.TAIL_WIND)
		var through := (anim.rotations[&"tail5"] as Quaternion).get_euler().y * side
		assert_gt(cocked, 0.3, "sweep %d: the tip is cocked to its side" % i)
		assert_lt(through, -0.3, "sweep %d: and whipped across to the other" % i)
		assert_lt(head, -0.2, "sweep %d: the head looks back over that side (+ yaw is left)" % i)
		assert_almost_eq(anim.strike_time(TAIL), AttackPose.TAIL_CONTACT, STEP * 1.5)
		anim.tailing = false
		run_for(AttackPose.TAIL_SECONDS)
		assert_eq(anim.tail_time(), -1.0, "over")
	assert_eq(sides, [1.0, -1.0, 1.0], "right, left, right")


func test_a_gust_raises_the_wings_then_beats_them_down() -> void:
	anim.mode = DragonMode.AIR
	anim.gusting = true
	run_for(AttackPose.GUST_WIND)
	var cocked := (anim.rotations[&"wing_r_arm"] as Quaternion).get_euler().z
	var reared := anim.body_pitch
	run_for(AttackPose.GUST_CONTACT - AttackPose.GUST_WIND)
	var through := (anim.rotations[&"wing_r_arm"] as Quaternion).get_euler().z
	assert_gt(cocked, 0.8, "the right wing is raised high (%.2f)" % cocked)
	assert_lt(through, -0.3, "then beaten down past level (%.2f)" % through)
	assert_gt(reared, anim.body_pitch, "the body rears into the wind-up and drives down with the stroke")
	assert_almost_eq(anim.strike_time(AttackPose.Kind.GUST), AttackPose.GUST_CONTACT, STEP * 1.5)
	anim.gusting = false
	run_for(AttackPose.GUST_SECONDS)
	assert_eq(anim.gust_time(), -1.0, "over")


func test_a_gust_on_the_ground_opens_the_wings() -> void:
	anim.mode = DragonMode.GROUND
	run_for(2.0)
	assert_gt(anim.wing_fold(), 0.99, "folded at rest")
	anim.gusting = true
	run_for(AttackPose.GUST_WIND)
	assert_lt(anim.wing_fold(), 0.1, "open by the end of the wind-up (%.2f)" % anim.wing_fold())
	anim.gusting = false
	run_for(AttackPose.GUST_SECONDS + 2.0)
	assert_gt(anim.wing_fold(), 0.99, "folded again after")


func test_hit_stop_nearly_stops_the_clock() -> void:
	anim.biting = true
	anim.update(STEP)
	var t := anim.bite_time()
	anim.hold(0.1)
	assert_true(anim.is_held())
	run_for(0.05)
	assert_lt(anim.bite_time() - t, 0.01, "the strike hangs")
	run_for(0.1)
	assert_false(anim.is_held())


func test_impact_lunge_moves_forward_and_eases_out() -> void:
	anim.impact_lunge(0.4)
	run_for(0.03)
	assert_lt(anim.body_shift.z, -0.2)
	run_for(ImpactRules.LUNGE_SECONDS)
	assert_almost_eq(anim.body_shift.z, 0.0, 0.001)


func test_a_flinch_shoves_away_from_the_blow() -> void:
	# Struck from the left: pushed to the right (+X), rolled away.
	anim.flinch(Vector3.RIGHT, 1.0)
	run_for(0.05)
	assert_gt(anim.body_shift.x, 0.15)
	assert_lt(anim.body_roll, -0.1)
	run_for(ImpactRules.FLINCH_SECONDS)
	assert_almost_eq(anim.body_shift.x, 0.0, 0.001)


func test_a_dead_dragon_does_not_strike() -> void:
	anim.dead = true
	run_for(1.0)
	anim.biting = true
	run_for(AttackPose.BITE_CONTACT)
	assert_eq(anim.body_shift, Vector3.ZERO)

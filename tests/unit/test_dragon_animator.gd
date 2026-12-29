extends GutTest

const STEP := 1.0 / 60.0

var anim: DragonAnimator


func before_each() -> void:
	anim = DragonAnimator.new()


func run_for(seconds: float) -> void:
	for i in int(seconds / STEP):
		anim.update(STEP)


func angle_of(bone: StringName) -> float:
	return (anim.rotations[bone] as Quaternion).get_angle()


func test_poses_every_animated_bone() -> void:
	var rig := DragonRig.new(DragonDef.new())
	for bone: StringName in anim.rotations:
		assert_ne(rig.index(bone), -1, "%s should be a rig bone" % bone)
	assert_gt(anim.rotations.size(), 20)


func test_wings_fold_on_the_ground_and_spread_in_the_air() -> void:
	run_for(1.0)
	assert_almost_eq(anim.wing_fold(), 1.0, 0.001)
	assert_gt(angle_of(&"wing_l_fore"), 1.0, "folded forearm")
	assert_almost_eq(anim.wing_scale, WingFold.FOLDED_SCALE, 0.001, "folded wings are drawn a little smaller")
	anim.mode = DragonMode.AIR
	run_for(1.0)
	assert_almost_eq(anim.wing_fold(), 0.0, 0.001)
	assert_lt(angle_of(&"wing_l_fore"), 0.2, "spread forearm")
	assert_almost_eq(anim.wing_scale, 1.0, 0.001)


func test_a_display_rears_up_and_spreads_the_wings() -> void:
	run_for(1.0)
	var pitch := anim.body_pitch
	anim.displaying = true
	run_for(1.0)
	assert_gt(anim.body_pitch, pitch + 0.4, "reared up")
	assert_almost_eq(anim.wing_fold(), 0.0, 0.001, "wings spread")
	assert_gt(angle_of(&"jaw"), 0.3, "calling (jaw open)")
	anim.displaying = false
	run_for(1.5)
	assert_almost_eq(anim.wing_fold(), 1.0, 0.001, "folded again after")
	assert_almost_eq(anim.body_pitch, pitch, 0.05)


func test_flapping_moves_the_wings_and_gliding_holds_them() -> void:
	anim.mode = DragonMode.AIR
	run_for(1.0)
	var glide_min := 10.0
	var glide_max := 0.0
	for i in 60:
		anim.update(STEP)
		glide_min = minf(glide_min, angle_of(&"wing_r_arm"))
		glide_max = maxf(glide_max, angle_of(&"wing_r_arm"))
	assert_lt(glide_max - glide_min, 0.1, "gliding wings stay nearly still")
	anim.flapping = true
	run_for(0.5)
	var up := -10.0
	var down := 10.0
	for i in 60:
		anim.update(STEP)
		var z := (anim.rotations[&"wing_r_arm"] as Quaternion).get_euler().z
		up = maxf(up, z)
		down = minf(down, z)
	assert_gt(up, 0.5, "right wing rises (+Z)")
	assert_lt(down, -0.4, "right wing beats down")


func test_wings_mirror_each_other() -> void:
	anim.mode = DragonMode.AIR
	anim.flapping = true
	run_for(1.3)
	var l := (anim.rotations[&"wing_l_arm"] as Quaternion).get_euler()
	var r := (anim.rotations[&"wing_r_arm"] as Quaternion).get_euler()
	assert_almost_eq(l.z, -r.z, 0.0001)
	assert_almost_eq(l.y, -r.y, 0.0001)


func test_legs_swing_only_when_moving() -> void:
	run_for(1.0)
	assert_lt(angle_of(&"leg_fl_upper"), 0.01, "standing still")
	anim.speed = 5.0
	var widest := 0.0
	var opposite := true
	for i in 120:
		anim.update(STEP)
		var fl := (anim.rotations[&"leg_fl_upper"] as Quaternion).get_euler().x
		var fr := (anim.rotations[&"leg_fr_upper"] as Quaternion).get_euler().x
		widest = maxf(widest, absf(fl))
		if i > 60 and absf(fl) > 0.3 and signf(fl) == signf(fr):
			opposite = false
	assert_gt(widest, 0.35, "legs swing when walking")
	assert_true(opposite, "left and right front legs are out of step")


func test_head_follows_the_look_direction_within_limits() -> void:
	anim.look_yaw = 1.0
	anim.look_pitch = 0.3
	run_for(1.0)
	assert_almost_eq(anim.head_yaw(), 1.0, 0.01)
	assert_almost_eq(anim.head_pitch(), 0.3, 0.01)
	var total := 0.0
	for bone: StringName in [&"neck1", &"neck2", &"neck3", &"head"]:
		total += (anim.rotations[bone] as Quaternion).get_euler().y
	assert_almost_eq(total, 1.0, 0.05, "neck and head share the turn")
	anim.look_yaw = 2.2
	run_for(1.0)
	assert_almost_eq(anim.head_yaw(), DragonAnimator.LOOK_YAW_MAX, 0.01, "clamped at the neck limit")
	anim.look_yaw = 3.0
	run_for(1.0)
	assert_almost_eq(anim.head_yaw(), 0.0, 0.01, "gives up looking straight behind")


func test_body_banks_into_turns_and_pitches_with_climb_in_the_air() -> void:
	anim.mode = DragonMode.AIR
	anim.speed = 18.0
	anim.turn_rate = 1.0
	anim.vertical_speed = -10.0
	run_for(2.0)
	assert_gt(anim.body_roll, 0.3, "left turn rolls the right side up")
	assert_lt(anim.body_pitch, -0.2, "nose down when sinking")
	anim.mode = DragonMode.GROUND
	anim.vertical_speed = 0.0
	anim.speed = 0.0  # (a gallop rocks the body)
	run_for(2.0)
	assert_almost_eq(anim.body_pitch, 0.0, 0.01)
	assert_lt(absf(anim.body_roll), 0.1)


func test_tail_swings_out_in_a_turn() -> void:
	anim.speed = 5.0
	anim.turn_rate = 2.0
	run_for(2.0)
	var yaw := 0.0
	for i in DragonRig.TAIL_BONES:
		yaw += (anim.rotations[StringName("tail%d" % (i + 1))] as Quaternion).get_euler().y
	assert_lt(yaw, -0.5, "tail lags behind a left turn")


func test_digging_rakes_the_front_claws_only_on_the_ground() -> void:
	run_for(1.0)
	var rest := angle_of(&"leg_fl_upper")
	anim.digging = true
	var angles := []
	for i in 30:
		anim.update(STEP)
		angles.append(angle_of(&"leg_fl_upper"))
	assert_gt(angles.max() - angles.min(), 0.3, "the claw moves back and forth")
	assert_gt(angles.max(), rest + 0.3, "and reaches forward")
	assert_almost_eq(angle_of(&"leg_hl_upper"), 0.0, 0.05, "hind legs stay planted")


func test_a_dead_dragon_lies_on_its_side_low_down() -> void:
	var a := DragonAnimator.new(DragonDef.new())
	a.dead = true
	for i in 120:
		a.update(1.0 / 60.0)
	assert_almost_eq(a.body_roll, DragonAnimator.DEAD_ROLL, 0.01, "rolled onto its side")
	assert_lt(a.body_bob, -0.5, "lowered to the ground")
	assert_almost_eq(a.wing_fold(), 1.0, 0.01, "wings folded")
	a.dead = false
	for i in 120:
		a.update(1.0 / 60.0)
	assert_almost_eq(a.body_roll, 0.0, 0.01, "back on its feet after respawning")


func test_on_the_ground_the_body_lies_along_the_slope() -> void:
	assert_almost_eq(Dragon.slope_pitch(1.0, 0.0, 2.0), atan(0.5), 0.001, "front higher: nose up")
	assert_almost_eq(Dragon.slope_pitch(0.0, 1.0, 2.0), -atan(0.5), 0.001)
	assert_eq(Dragon.slope_pitch(5.0, 0.0, 1.0), 0.7, "never steeper than a sane slope")
	var a := DragonAnimator.new(DragonDef.new())
	a.mode = DragonMode.GROUND
	a.ground_pitch = 0.3
	for i in 120:
		a.update(1.0 / 60.0)
	assert_almost_eq(a.body_pitch, 0.3, 0.01, "uphill: the body pitches up")


## Range of `value()` over `seconds` of updates.
func _swing_of(seconds: float, value: Callable) -> float:
	var lo := INF
	var hi := -INF
	for i in int(seconds / STEP):
		anim.update(STEP)
		var v: float = value.call()
		lo = minf(lo, v)
		hi = maxf(hi, v)
	return hi - lo


func test_walking_steps_one_foot_at_a_time_like_a_cat() -> void:
	anim.speed = 4.0
	run_for(2.0)
	# Lateral walk: the hind left foot lands a quarter stride before the fore left.
	assert_almost_eq(DragonGait.offset(&"fl", anim.run_amount()) - DragonGait.offset(&"hl", anim.run_amount()), 0.25, 0.001)
	assert_eq(anim.run_amount(), 0.0, "walking speed is not a gallop")


func test_the_back_bends_and_the_body_rocks_only_when_galloping() -> void:
	var chest := func() -> float: return (anim.rotations[&"chest"] as Quaternion).get_euler().x
	var pitch := func() -> float: return anim.body_pitch
	anim.speed = 4.0
	run_for(2.0)
	assert_lt(_swing_of(2.0, chest), 0.01, "a walking back stays straight")
	assert_lt(_swing_of(2.0, pitch), 0.01, "a walking body does not rock")
	anim.speed = anim._def.run_speed
	run_for(2.0)
	assert_almost_eq(anim.run_amount(), 1.0, 0.001)
	assert_gt(_swing_of(2.0, chest), DragonAnimator.SPINE_FLEX, "a galloping back arches and stretches")
	assert_gt(_swing_of(2.0, pitch), DragonAnimator.GALLOP_ROCK, "a galloping body rocks")


## The head's pitch in the world: body pitch plus the chain chest → neck → head.
func _head_pitch_in_world() -> float:
	var q := Quaternion(Vector3.RIGHT, anim.body_pitch) * (anim.rotations[&"chest"] as Quaternion)
	for i in DragonRig.NECK_BONES:
		q = q * (anim.rotations[StringName("neck%d" % (i + 1))] as Quaternion)
	q = q * (anim.rotations[&"head"] as Quaternion)
	return (q * Vector3.FORWARD).y


func test_the_head_nods_with_the_stride_and_more_at_a_gallop() -> void:
	run_for(1.0)
	var still := _swing_of(2.0, _head_pitch_in_world)
	anim.speed = anim._def.walk_speed
	run_for(2.0)
	var walk := _swing_of(2.0, _head_pitch_in_world)
	anim.speed = anim._def.run_speed
	run_for(3.0)
	var run := _swing_of(2.0, _head_pitch_in_world)
	assert_gt(walk, still + 0.05, "a walking head nods")
	assert_gt(run, walk * 1.5, "a galloping head nods more than a walking one")


func test_the_walking_nod_dips_as_each_fore_foot_lands() -> void:
	anim.speed = anim._def.walk_speed
	run_for(2.0)
	# Count the dips over a whole number of strides: two a stride.
	var strides := 0.0
	var dips := 0
	var last := _head_pitch_in_world()
	var falling := false
	var prev_phase := anim.walk_phase()
	while strides < 4.0:
		anim.update(STEP)
		var now := _head_pitch_in_world()
		if falling and now > last:
			dips += 1
		falling = now < last
		last = now
		strides += fposmod(anim.walk_phase() - prev_phase, TAU) / TAU
		prev_phase = anim.walk_phase()
	assert_almost_eq(dips, 8, 1, "two nods a stride")


func test_galloping_spends_time_with_no_foot_down() -> void:
	var run := 1.0
	var none := 0
	for i in 200:
		if DragonGait.feet_down(i / 200.0, run) == 0:
			none += 1
	assert_gt(none, 0, "a gallop has a moment in the air")


## Where the leg's ankle is in the leg's plane (height, along) from the
## animator's rotations, as the skeleton would place it.
func _ankle(leg: StringName) -> Vector2:
	var rig := DragonRig.new(anim._def)
	var top := rig.position_of(StringName("leg_%s_upper" % leg))
	var knee := rig.position_of(StringName("leg_%s_lower" % leg))
	var ankle := rig.position_of(StringName("leg_%s_foot" % leg))
	var upper := (anim.rotations[StringName("leg_%s_upper" % leg)] as Quaternion).get_euler().x
	var lower := (anim.rotations[StringName("leg_%s_lower" % leg)] as Quaternion).get_euler().x
	var p := Vector2(top.y, top.z)
	p += Vector2(knee.y - top.y, knee.z - top.z).rotated(upper)
	p += Vector2(ankle.y - knee.y, ankle.z - knee.z).rotated(upper + lower)
	return p


func test_a_walking_foot_stays_planted_on_the_ground() -> void:
	anim.speed = anim._def.walk_speed
	run_for(3.0)
	var rest := DragonRig.new(anim._def).position_of(&"leg_hl_foot")
	var worst_slide := 0.0
	var worst_float := 0.0
	var planted := 0
	var last := Vector2.INF
	for i in 120:
		anim.update(STEP)
		var t := DragonGait.leg_phase(anim.walk_phase() / TAU, &"hl", anim.run_amount())
		var at := _ankle(&"hl")
		# Mid-stance (before the roll onto the toes).
		if t > 0.05 and t < DragonGait.duty(0.0) * 0.65:
			# In the world the body moves forward at `speed`, so a planted foot
			# moves back under the body at the same pace.
			if last != Vector2.INF:
				var slide := absf((at.y - last.y) / STEP - anim.speed)
				worst_slide = maxf(worst_slide, slide)
			worst_float = maxf(worst_float, absf(at.x + anim.body_bob - rest.y))
			planted += 1
			last = at
		else:
			last = Vector2.INF
	assert_gt(planted, 10)
	assert_lt(worst_slide, anim.speed * 0.25, "a planted foot barely slides (worst %.2f m/s)" % worst_slide)
	assert_lt(worst_float, 0.03, "a planted foot stays on the ground (worst %.3f m)" % worst_float)


func test_walking_the_shoulders_swing_and_the_body_sways() -> void:
	var chest_yaw := func() -> float: return (anim.rotations[&"chest"] as Quaternion).get_euler().y
	var roll := func() -> float: return anim.body_roll
	run_for(1.0)
	assert_lt(_swing_of(2.0, chest_yaw), 0.005, "standing still")
	anim.speed = anim._def.walk_speed
	run_for(2.0)
	assert_gt(_swing_of(2.0, chest_yaw), DragonAnimator.WALK_SHOULDER, "walking shoulders swing")
	assert_gt(_swing_of(2.0, roll), DragonAnimator.WALK_SWAY, "a walking body sways")
	anim.speed = anim._def.run_speed
	run_for(3.0)
	assert_lt(_swing_of(2.0, chest_yaw), 0.005, "galloping shoulders do not swing round")


func test_the_neck_pulls_in_against_a_wall() -> void:
	var def := DragonDef.new()
	var rig := DragonRig.new(def)
	anim = DragonAnimator.new(def)
	anim.update(0.1)
	for bone: StringName in [&"neck2", &"neck3", &"head"]:
		assert_almost_eq((anim.positions[bone] as Vector3).distance_to(rig.local_position(rig.index(bone))), 0.0, 0.0001, "%s at rest with the neck out" % bone)
	anim.head_pull = 1.0
	anim.update(0.1)
	var keep := HeadClearance.neck_scale(1.0)
	for bone: StringName in [&"neck2", &"neck3", &"head"]:
		var rest := rig.local_position(rig.index(bone))
		assert_almost_eq((anim.positions[bone] as Vector3).length(), rest.length() * keep, 0.0001, "%s pulled in" % bone)
	assert_false(anim.positions.has(&"neck1"), "the neck's base stays on the chest")

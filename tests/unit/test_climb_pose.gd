extends GutTest
## ClimbPose and the animator's climbing pose (docs/design/climbing.md,
## "Look"): the feet lie on the surface, the belly near it, a diagonal crawl
## that steps the way it moves, the tail and head clear of the surface.

const STEP := 1.0 / 60.0

var def: DragonDef
var rig: DragonRig
var anim: DragonAnimator
var reach: float


func before_each() -> void:
	def = DragonDef.new()
	rig = DragonRig.new(def)
	anim = DragonAnimator.new(def)
	reach = def.body_radius * 1.4 + DragonClimb.HOLD
	anim.mode = DragonMode.CLING
	anim.climb_pitch = PI * 0.5
	anim.climb_reach = reach


func run_for(seconds: float) -> void:
	for i in int(seconds / STEP):
		anim.update(STEP)


## Each bone's model-space transform as drawn (DragonModel: pivot at leg
## height turned by the body's pitch and roll, the skeleton under it).
func posed() -> Array[Transform3D]:
	var pivot := Transform3D(Basis.from_euler(Vector3(anim.body_pitch, 0.0, anim.body_roll)),
			Vector3(anim.body_shift.x, def.leg_length + anim.body_bob + anim.body_shift.y, anim.body_shift.z))
	var skeleton := pivot * Transform3D(Basis.IDENTITY, Vector3(0.0, -def.leg_length, 0.0))
	var out: Array[Transform3D] = []
	for i in rig.bone_count():
		var rot: Quaternion = anim.rotations.get(rig.names[i], Quaternion.IDENTITY)
		var local := Transform3D(Basis(rot), rig.local_position(i))
		var parent := rig.parents[i]
		out.append((out[parent] if parent >= 0 else skeleton) * local)
	return out


func at(pose: Array[Transform3D], bone: StringName) -> Vector3:
	return pose[rig.index(bone)].origin


## How far a point is off the wall (the wall is the plane z = -reach in
## model space; + on the dragon's side).
func off_wall(p: Vector3) -> float:
	return p.z + reach


# --- Rules -------------------------------------------------------------------

func test_diagonal_pairs_step_together() -> void:
	for s in [0.0, 0.3, 0.77]:
		assert_almost_eq(ClimbPose.leg_phase(s, &"fl"), ClimbPose.leg_phase(s, &"hr"), 0.0001)
		assert_almost_eq(ClimbPose.leg_phase(s, &"fr"), ClimbPose.leg_phase(s, &"hl"), 0.0001)
		assert_almost_eq(fposmod(ClimbPose.leg_phase(s, &"fl") - ClimbPose.leg_phase(s, &"fr"), 1.0), 0.5, 0.0001)


func test_a_planted_foot_slides_against_the_motion() -> void:
	var up := Vector2(0.0, 1.0)
	assert_gt(ClimbPose.foot_offset(up, 0.3, 0.0).y, 0.29, "Planted ahead (toward the head)")
	assert_lt(ClimbPose.foot_offset(up, 0.3, ClimbPose.DUTY * 0.999).y, -0.29, "Lifts behind")
	# Climbing down it runs the other way.
	var down := Vector2(0.0, -1.0)
	assert_lt(ClimbPose.foot_offset(down, 0.3, 0.0).y, -0.29)
	assert_gt(ClimbPose.foot_offset(down, 0.3, ClimbPose.DUTY * 0.999).y, 0.29)
	# Sideways, across.
	var right := Vector2(1.0, 0.0)
	assert_gt(ClimbPose.foot_offset(right, 0.3, 0.0).x, 0.29)
	assert_almost_eq(ClimbPose.foot_offset(right, 0.3, 0.0).y, 0.0, 0.0001)
	assert_eq(ClimbPose.foot_offset(Vector2.ZERO, 0.3, 0.2), Vector2.ZERO, "Still: no slide")


func test_feet_lift_only_in_the_swing() -> void:
	assert_eq(ClimbPose.lift(0.3), 0.0)
	assert_gt(ClimbPose.lift((1.0 + ClimbPose.DUTY) * 0.5), 0.99)


func test_motion_on_a_wall() -> void:
	var n := Vector3(0.0, 0.0, 1.0)  # a wall facing +Z; the dragon faces -Z
	var facing := Vector3(0.0, 0.0, -1.0)
	assert_almost_eq(ClimbPose.motion_on(Vector3(0.0, 3.0, 0.0), n, facing).y, 3.0, 0.001, "Up the wall is up the body")
	assert_almost_eq(ClimbPose.motion_on(Vector3(0.0, 3.0, 0.0), n, facing).x, 0.0, 0.001)
	# The same right as DragonClimb.velocity's move.x.
	var right := ClimbPose.motion_on(DragonClimb.velocity({"normal": n, "gap": DragonClimb.HOLD}, facing, Vector2(1.0, 0.0), 2.0), n, facing)
	assert_almost_eq(right.x, 2.0, 0.001)
	assert_almost_eq(ClimbPose.motion_on(Vector3(0.0, 0.0, -2.0), n, facing).length(), 0.0, 0.001, "The pull to the wall is not a crawl")


func test_gravity_and_the_tail() -> void:
	assert_almost_eq(ClimbPose.gravity_in_body(0.0), Vector3(0.0, -1.0, 0.0), Vector3.ONE * 0.001)
	assert_almost_eq(ClimbPose.gravity_in_body(PI * 0.5), Vector3(0.0, 0.0, 1.0), Vector3.ONE * 0.001, "On a wall down is toward the tail")
	assert_almost_eq(ClimbPose.tail_hang(PI * 0.5), ClimbPose.TAIL_CLEAR, 0.001, "Along the wall, just clear of it")
	assert_gt(ClimbPose.tail_hang(2.0), 0.3, "Under a roof it hangs off it")
	var p := ClimbPose.tail_pitches(DragonRig.TAIL_ANGLES, 0.1, 1.0)
	assert_eq(p.size(), DragonRig.TAIL_BONES)
	assert_lt(p[0], 0.0, "The first bone lifts the drooping tail")
	assert_eq(ClimbPose.tail_pitches(DragonRig.TAIL_ANGLES, 0.1, 0.0), [0.0, 0.0, 0.0, 0.0, 0.0])


# --- The animator's pose -------------------------------------------------------

func test_hanging_still_the_feet_are_on_the_wall() -> void:
	run_for(1.5)
	var pose := posed()
	var ankle := def.leg_length * 0.1  # the ankle's rest height over a flat foot
	for leg: StringName in DragonRig.LEGS:
		var foot := at(pose, StringName("leg_%s_foot" % leg))
		assert_almost_eq(off_wall(foot), ankle, 0.2, "%s's foot on the wall (%.2f m off)" % [leg, off_wall(foot)])


func test_the_belly_lies_near_the_wall() -> void:
	run_for(1.5)
	var pose := posed()
	var hips := at(pose, &"hips")
	var chest := at(pose, &"chest")
	for p: Vector3 in [hips, chest]:
		var belly := off_wall(p) - def.body_radius
		assert_between(belly, 0.0, 0.45, "Belly %.2f m off the wall" % belly)


func test_the_legs_sprawl_out() -> void:
	run_for(1.5)
	var pose := posed()
	for leg: StringName in DragonRig.LEGS:
		var side := 1.0 if leg == &"fr" or leg == &"hr" else -1.0
		var knee := at(pose, StringName("leg_%s_lower" % leg))
		var top := at(pose, StringName("leg_%s_upper" % leg))
		assert_gt((knee.x - top.x) * side, 0.15, "%s's knee sticks out" % leg)


func test_tail_and_head_stay_off_the_wall() -> void:
	for move: Vector2 in [Vector2.ZERO, Vector2(0.0, 3.5), Vector2(3.0, 0.0)]:
		anim.climb_move = move
		run_for(1.3)
		var pose := posed()
		for i in DragonRig.TAIL_BONES:
			var p := at(pose, StringName("tail%d" % (i + 1)))
			assert_gt(off_wall(p), 0.05, "tail%d off the wall (move %s)" % [i + 1, move])
		var tip: Vector3 = pose[rig.index(&"tail5")] * (rig.points[&"tail_tip"] - rig.position_of(&"tail5"))
		assert_gt(off_wall(tip), 0.0, "The tail's tip off the wall")
		var head := at(pose, &"head")
		assert_gt(off_wall(head), def.body_radius * 0.5, "The head off the wall")
		assert_gt(head.y, at(pose, &"chest").y, "The head is up the wall from the chest")


func test_crawling_planted_feet_stay_on_the_wall_and_lifted_ones_clear_it() -> void:
	anim.climb_move = Vector2(0.0, 3.5)
	run_for(1.0)
	var ankle := def.leg_length * 0.1
	var lifted_seen := false
	for k in 40:
		anim.update(STEP)
		var pose := posed()
		var stride := anim.walk_phase() / TAU
		for leg: StringName in DragonRig.LEGS:
			var t := ClimbPose.leg_phase(stride, leg)
			var off := off_wall(at(pose, StringName("leg_%s_foot" % leg)))
			if t < ClimbPose.DUTY:
				assert_almost_eq(off, ankle, 0.25, "Planted %s on the wall (%.2f)" % [leg, off])
			elif ClimbPose.lift(t) > 0.8:
				lifted_seen = true
				assert_gt(off, ankle + 0.05, "Lifted %s clear of the wall" % leg)
	assert_true(lifted_seen, "Some foot lifted")


func test_the_crawl_moves_the_stride_and_still_does_not() -> void:
	run_for(0.5)
	var still := anim.walk_phase()
	run_for(0.5)
	assert_almost_eq(anim.walk_phase(), still, 0.001, "Hanging still: no stride")
	anim.climb_move = Vector2(0.0, -3.0)
	var before := anim.walk_phase()
	run_for(0.2)
	assert_ne(anim.walk_phase(), before, "Climbing down strides too")


func test_the_spine_waves_while_crawling() -> void:
	anim.climb_move = Vector2(0.0, 3.5)
	run_for(1.0)
	var yaws := []
	for k in 30:
		anim.update(STEP)
		yaws.append((anim.rotations[&"hips"] as Quaternion).get_euler().y)
	assert_gt(yaws.max() - yaws.min(), 0.05, "The hips swing side to side")


func test_on_the_ground_nothing_changes() -> void:
	anim.mode = DragonMode.GROUND
	anim.climb_pitch = 0.0
	run_for(2.0)
	assert_almost_eq(anim.body_shift.length(), 0.0, 0.0001)
	assert_almost_eq((anim.rotations[&"hips"] as Quaternion).get_angle(), 0.0, 0.0001)
	var upper := anim.rotations[&"leg_fl_upper"] as Quaternion
	assert_almost_eq((upper * Vector3.RIGHT).y, 0.0, 0.0001, "No turn out on the ground")

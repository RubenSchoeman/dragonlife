extends GutTest
## TargetRules: R picks the best body in a cone round the aim dot (angle,
## distance, dragons first) within reach; a tap on the target goes to the
## next; a target is dropped far away or dead; tap or hold.


## A ray from the origin looking along -Z (yaw 0), level.
func _ray() -> Array[Vector3]:
	var ray: Array[Vector3] = [Vector3.ZERO, Vector3(0, 0, -1)]
	return ray


func test_picks_what_the_dot_is_on() -> void:
	var centres := PackedVector3Array([Vector3(10, 0, -20), Vector3(0, 0, -30), Vector3(-5, 0, -10)])
	var radii := PackedFloat32Array([1.0, 1.0, 1.0])
	assert_eq(TargetRules.pick(_ray(), Vector3.ZERO, centres, radii), 1)


func test_nothing_near_the_dot_picks_nothing() -> void:
	var centres := PackedVector3Array([Vector3(10, 0, -10), Vector3(0, 0, 20)])
	var radii := PackedFloat32Array([1.0, 1.0])
	assert_eq(TargetRules.pick(_ray(), Vector3.ZERO, centres, radii), -1, "one far off the dot, one behind")


func test_out_of_range_is_not_picked() -> void:
	var centres := PackedVector3Array([Vector3(0, 0, -(TargetRules.PICK_RANGE + 10.0))])
	var radii := PackedFloat32Array([1.0])
	assert_eq(TargetRules.pick(_ray(), Vector3.ZERO, centres, radii), -1)


func test_a_dragon_is_picked_from_as_far_as_a_call_reaches() -> void:
	var radii := PackedFloat32Array([1.0])
	var at := PackedVector3Array([Vector3(0, 0, -(EmoteRules.CALL_RANGE - 1.0))])
	assert_eq(TargetRules.pick(_ray(), Vector3.ZERO, at, radii, PackedByteArray([1])), 0)
	assert_eq(TargetRules.pick(_ray(), Vector3.ZERO, at, radii, PackedByteArray([0])), -1, "an animal is not")
	at = PackedVector3Array([Vector3(0, 0, -(TargetRules.DRAGON_RANGE + 10.0))])
	assert_eq(TargetRules.pick(_ray(), Vector3.ZERO, at, radii, PackedByteArray([1])), -1)
	assert_gt(EmoteRules.CALL_RANGE, AggressionRules.SIGHT, "called before it notices the caller")
	assert_gt(AggressionRules.SUITOR_SIGHT, EmoteRules.CALL_RANGE, "and it keeps the caller in sight")


func test_a_big_body_counts_its_size() -> void:
	# 12 m off the line at 30 m is ~0.38 rad: outside the cone for a small body, not for a 5 m one.
	var centres := PackedVector3Array([Vector3(12, 0, -30)])
	assert_eq(TargetRules.pick(_ray(), Vector3.ZERO, centres, PackedFloat32Array([0.5])), -1)
	assert_eq(TargetRules.pick(_ray(), Vector3.ZERO, centres, PackedFloat32Array([5.0])), 0)


func test_near_the_dot_is_enough() -> void:
	# 10 degrees off at 40 m: no exact aim needed.
	var centres := PackedVector3Array([Vector3(40.0 * sin(0.17), 0, -40.0 * cos(0.17))])
	assert_eq(TargetRules.pick(_ray(), Vector3.ZERO, centres, PackedFloat32Array([1.0])), 0)
	var outside := PackedVector3Array([Vector3(40.0 * sin(TargetRules.CONE + 0.1), 0, -40.0 * cos(TargetRules.CONE + 0.1))])
	assert_eq(TargetRules.pick(_ray(), Vector3.ZERO, outside, PackedFloat32Array([0.2])), -1, "outside the cone")


func test_a_dragon_beats_an_animal_as_near_the_dot() -> void:
	# A deer 0.05 rad off the dot, a big body 0.09 rad off.
	var centres := PackedVector3Array([Vector3(1.5, 0, -20), Vector3(-4, 0, -22)])
	var radii := PackedFloat32Array([0.5, 2.0])
	assert_eq(TargetRules.pick(_ray(), Vector3.ZERO, centres, radii), 0, "without kinds: the deer nearer the dot")
	assert_eq(TargetRules.pick(_ray(), Vector3.ZERO, centres, radii, PackedByteArray([0, 1])), 1, "the dragon a little further off")
	assert_eq(TargetRules.pick(_ray(), Vector3.ZERO, PackedVector3Array([Vector3(0, 0, -20), Vector3(-9, 0, -22)]),
			PackedFloat32Array([0.5, 2.0]), PackedByteArray([0, 1])), 0, "but not over an animal right on the dot")


func test_ranked_best_first() -> void:
	var centres := PackedVector3Array([Vector3(4, 0, -20), Vector3(0, 0, -25), Vector3(0, 0, 25), Vector3(-2, 0, -20)])
	var radii := PackedFloat32Array([0.5, 0.5, 0.5, 0.5])
	assert_eq(TargetRules.rank(_ray(), Vector3.ZERO, centres, radii), PackedInt32Array([1, 3, 0]), "the one behind is out")


func test_tap_on_the_target_cycles() -> void:
	var ranked := PackedInt32Array([4, 2, 7])
	assert_eq(TargetRules.next(ranked, 4, PackedInt32Array([4])), 2, "from the best to the next")
	assert_eq(TargetRules.next(ranked, 2, PackedInt32Array([4, 2])), 7)
	assert_eq(TargetRules.next(ranked, 7, PackedInt32Array([4, 2, 7])), 4, "round again")
	assert_eq(TargetRules.next(PackedInt32Array([4]), 4, PackedInt32Array([4])), -1, "alone: none (the tap clears)")


func test_of_two_on_the_dot_the_nearer_wins() -> void:
	var centres := PackedVector3Array([Vector3(0, 0, -40), Vector3(0, 0, -15)])
	var radii := PackedFloat32Array([1.0, 1.0])
	assert_eq(TargetRules.pick(_ray(), Vector3.ZERO, centres, radii), 1)


func test_kept_while_alive_and_near() -> void:
	assert_true(TargetRules.keeps(Vector3.ZERO, Vector3(0, 0, 100), true))
	assert_false(TargetRules.keeps(Vector3.ZERO, Vector3(0, 0, TargetRules.KEEP_RANGE + 1.0), true), "too far")
	assert_false(TargetRules.keeps(Vector3.ZERO, Vector3(0, 0, 10), false), "dead")


func test_tap_or_hold() -> void:
	assert_false(TargetRules.is_hold(0.1))
	assert_true(TargetRules.is_hold(TargetRules.HOLD))


func test_reach_widens_picking_and_keeping() -> void:
	var ray: Array[Vector3] = [Vector3.ZERO, Vector3(0, 0, -1)]
	var far := PackedVector3Array([Vector3(0, 0, -(TargetRules.PICK_RANGE + 10.0))])
	var radii := PackedFloat32Array([0.5])
	assert_eq(TargetRules.rank(ray, Vector3.ZERO, far, radii).size(), 0, "past the base reach")
	assert_eq(TargetRules.rank(ray, Vector3.ZERO, far, radii, PackedByteArray(), TargetRules.PICK_RANGE * 1.2).size(), 1, "Keen senses reaches it")
	assert_eq(TargetRules.keep_range(TargetRules.PICK_RANGE), TargetRules.KEEP_RANGE)
	assert_almost_eq(TargetRules.keep_range(TargetRules.PICK_RANGE * 2.0), TargetRules.KEEP_RANGE * 2.0, 0.001)
	var at := Vector3(0, 0, TargetRules.KEEP_RANGE + 10.0)
	assert_false(TargetRules.keeps(Vector3.ZERO, at, true))
	assert_true(TargetRules.keeps(Vector3.ZERO, at, true, TargetRules.keep_range(TargetRules.PICK_RANGE * 1.2)))

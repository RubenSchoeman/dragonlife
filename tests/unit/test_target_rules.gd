extends GutTest
## TargetRules: R picks the body nearest the aim dot within reach; a target
## is dropped far away or dead; tap or hold.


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


func test_a_big_body_counts_its_size() -> void:
	# 6 m off the line at 30 m is ~0.2 rad: too far for a small body, not for a 5 m one.
	var centres := PackedVector3Array([Vector3(6, 0, -30)])
	assert_eq(TargetRules.pick(_ray(), Vector3.ZERO, centres, PackedFloat32Array([0.5])), -1)
	assert_eq(TargetRules.pick(_ray(), Vector3.ZERO, centres, PackedFloat32Array([5.0])), 0)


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

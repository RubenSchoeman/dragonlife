extends GutTest
## HeadClearance (docs/design/night_vision.md, "Head out of the walls").


func test_pull_in_fast_out_slow_held_at_the_edge() -> void:
	var pull := HeadClearance.step(0.0, true, false, 0.1)
	assert_almost_eq(pull, HeadClearance.PULL_IN * 0.1, 0.0001, "blocked: pulls in")
	assert_eq(HeadClearance.step(pull, false, false, 0.1), pull, "clear now but not with the neck out: held")
	assert_almost_eq(HeadClearance.step(pull, false, true, 0.1), maxf(pull - HeadClearance.PULL_OUT * 0.1, 0.0), 0.0001, "all clear: stretches out")
	assert_eq(HeadClearance.step(0.9, true, false, 10.0), 1.0, "no further than all the way")
	assert_eq(HeadClearance.step(0.1, false, true, 10.0), 0.0)
	assert_gt(HeadClearance.PULL_IN, HeadClearance.PULL_OUT, "in faster than out")


func test_neck_scale_and_full_tip() -> void:
	assert_eq(HeadClearance.neck_scale(0.0), 1.0)
	assert_almost_eq(HeadClearance.neck_scale(1.0), 1.0 - HeadClearance.SHORTEN, 0.0001)
	var base := Vector3(1.0, 2.0, 3.0)
	var tip := base + Vector3(0.0, 0.0, -2.0)
	var full := HeadClearance.full_tip(base, tip, 0.5)
	assert_almost_eq(full.distance_to(base), 4.0, 0.0001, "undoes the pull")
	assert_eq(HeadClearance.full_tip(base, tip, 1.0), tip)


func test_eye_stops_short_of_the_wall() -> void:
	var anchor := Vector3.ZERO
	var eye := Vector3(0.0, 0.0, -4.0)
	assert_eq(HeadClearance.clear_eye(anchor, eye, 1.0), eye, "clear: on the head")
	assert_eq(HeadClearance.clear_eye(anchor, eye, 0.25), Vector3(0.0, 0.0, -1.0), "blocked: where the sweep stopped")
	assert_eq(HeadClearance.clear_eye(anchor, eye, -1.0), anchor)

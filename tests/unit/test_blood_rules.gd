extends GutTest
## BloodRules: how big a burst of blood is and who sees it. See
## docs/design/fauna.md, "Blood".


func test_no_hurt_no_blood() -> void:
	assert_eq(BloodRules.pieces(0.0, 1.0), 0)
	assert_eq(BloodRules.pieces(-5.0, 1.0), 0)


func test_harder_hits_and_bigger_bodies_bleed_more() -> void:
	assert_gt(BloodRules.pieces(30.0, 1.0), BloodRules.pieces(5.0, 1.0))
	assert_gt(BloodRules.pieces(20.0, 1.0), BloodRules.pieces(20.0, 0.3))
	assert_gt(BloodRules.speed(1.5).y, BloodRules.speed(0.3).y)


func test_bursts_stay_within_bounds() -> void:
	assert_eq(BloodRules.pieces(0.01, 0.1), BloodRules.MIN_PIECES)
	assert_eq(BloodRules.pieces(500.0, 3.0), BloodRules.MAX_PIECES)


func test_seen_within_range_only() -> void:
	var at := Vector3(0.0, 10.0, 0.0)
	assert_true(BloodRules.sees(at, at + Vector3(BloodRules.RANGE - 1.0, 0.0, 0.0)))
	assert_false(BloodRules.sees(at, at + Vector3(BloodRules.RANGE + 1.0, 0.0, 0.0)))
	var peers := BloodRules.seen_by(at, {2: at + Vector3(10.0, 0.0, 0.0), 3: at + Vector3(0.0, 0.0, 500.0)})
	assert_eq(peers, [2] as Array[int])

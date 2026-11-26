extends GutTest
## CatPose: a big cat's legs, back and tail (owner request 2026-11-26).

const HIP := 0.55


func test_standing_still_the_legs_are_straight() -> void:
	var p := CatPose.at(0.3, 0.0, 0.0, HIP, 1.0)
	for i in 4:
		assert_almost_eq(p.hip[i], 0.0, 0.0001)
		assert_almost_eq(p.knee[i], 0.0, 0.0001)
	assert_almost_eq(p.pitch, 0.0, 0.0001)
	assert_almost_eq(p.rise, 0.0, 0.0001)


func test_a_planted_foot_sweeps_back_and_a_swinging_one_folds() -> void:
	var run := 0.0
	var duty := DragonGait.duty(run)
	# The hind left foot comes down at stride 0 in the walk.
	var down := CatPose.at(0.001, 1.4, run, HIP, 0.0)
	var late := CatPose.at(duty * 0.9, 1.4, run, HIP, 0.0)
	assert_gt(down.hip[2], 0.0, "Comes down forward")
	assert_lt(late.hip[2], 0.0, "Ends its stance behind")
	assert_almost_eq(down.knee[2], 0.0, 0.0001, "Straight while planted")
	var swing := CatPose.at(duty + (1.0 - duty) * 0.5, 1.4, run, HIP, 0.0)
	assert_lt(swing.knee[2], -0.5, "Folds mid-swing")


func test_the_sweep_matches_the_ground_covered() -> void:
	# Over the stance the foot moves back as far as the body moves forward.
	var speed := 1.4
	var stance := DragonGait.stride_length(speed, HIP, 0.0) * DragonGait.duty(0.0)
	var p := CatPose.at(0.0, speed, 0.0, HIP, 0.0)
	assert_almost_eq(2.0 * HIP * sin(p.hip[2]), stance, 0.02)


func test_walk_is_lateral_and_gallop_rotary() -> void:
	# Walking, one foot after another a quarter stride apart; galloping, the
	# hind feet then the fore feet.
	assert_almost_eq(DragonGait.offset(CatPose.LEGS[0], 0.0), 0.25, 0.001)
	assert_almost_eq(DragonGait.offset(CatPose.LEGS[2], 1.0), 0.0, 0.001)
	assert_almost_eq(DragonGait.offset(CatPose.LEGS[3], 1.0), 0.1, 0.001)


func test_gallop_flexes_the_back_and_lifts_the_tail() -> void:
	var walk := CatPose.at(0.25, 1.4, 0.0, HIP, 0.0)
	var gallop := CatPose.at(0.25, 13.5, 1.0, HIP, 0.0)
	assert_almost_eq(walk.pitch, 0.0, 0.0001)
	assert_almost_eq(gallop.pitch, CatPose.FLEX, 0.0001)
	assert_lt(gallop.tail_lift, walk.tail_lift, "The tail streams out behind")
	assert_gt(absf(walk.roll), 0.0, "Walking, the body sways")
	for i in 4:
		assert_lte(absf(gallop.hip[i]), CatPose.MAX_SWING + 0.0001)


func test_the_tail_sways_when_it_stands() -> void:
	var a := CatPose.at(0.0, 0.0, 0.0, HIP, 0.0)
	var b := CatPose.at(0.0, 0.0, 0.0, HIP, 1.0)
	assert_ne(a.tail_sway, b.tail_sway)


func test_cat_legs_and_tail_start_inside_the_body() -> void:
	# Owner request 2026-11-26: the legs and tail were not joined to the body.
	for id in ["leopard", "snow_leopard", "black_panther"]:
		var def: FaunaDef = load("res://content/fauna/%s.tres" % id)
		var m := CreatureMeshBuilder.build(def)
		assert_true(m.has("leg_upper") and m.has("tail_base"), "%s has jointed legs and its own tail" % id)
		var thick := maxf(def.height - def.leg_length, 0.2)
		var centre := Vector3(0.0, def.leg_length + thick * 0.5, 0.0)
		var radii := Vector3(thick * 0.48, thick * 0.5, def.length * 0.5 * 0.62)
		var inside := func(p: Vector3) -> bool:
			var q := (p - centre) / radii
			return q.length_squared() < 1.0
		for hip: Vector3 in m["hips"]:
			assert_true(inside.call(hip), "%s: a hip %s is inside the torso" % [id, hip])
			assert_almost_eq(hip.y + (m["knee"] as Vector3).y * (1.0 / CreatureMeshBuilder.CAT_UPPER), 0.0, 0.001, "and its leg reaches the ground")
		assert_true(inside.call(m["tail_root"]), "%s: the tail is rooted inside the rump" % id)

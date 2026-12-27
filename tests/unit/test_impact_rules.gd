extends GutTest
## ImpactRules: how hard a melee blow lands on screen.


func test_effects_grow_with_damage_within_bounds() -> void:
	assert_lt(ImpactRules.lunge(2.0), ImpactRules.lunge(20.0))
	assert_lt(ImpactRules.stop(2.0), ImpactRules.stop(20.0))
	assert_lt(ImpactRules.flinch(2.0), ImpactRules.flinch(20.0))
	assert_eq(ImpactRules.lunge(500.0), ImpactRules.LUNGE.y)
	assert_eq(ImpactRules.stop(0.0), ImpactRules.STOP.x)
	assert_gte(ImpactRules.flinch(0.0), 0.4, "a scratch still jolts")
	assert_eq(ImpactRules.flinch(1000.0), 1.0)


func test_being_struck_shakes_more_than_striking() -> void:
	for lost in [1.0, 10.0, 40.0]:
		assert_gt(ImpactRules.shake(lost, true), ImpactRules.shake(lost, false))
	assert_lte(ImpactRules.shake(1000.0, true), 1.0)


func test_the_delay_lands_on_contact() -> void:
	assert_almost_eq(ImpactRules.delay(0.12, 0.0), 0.12, 0.0001)
	assert_almost_eq(ImpactRules.delay(0.12, 0.05), 0.07, 0.0001)
	assert_eq(ImpactRules.delay(0.12, 0.3), 0.0, "late events show at once")


func test_jolt_peaks_early_and_eases_out() -> void:
	var s := ImpactRules.FLINCH_SECONDS
	assert_eq(ImpactRules.jolt(-0.01, s), 0.0)
	assert_almost_eq(ImpactRules.jolt(s * 0.15, s), 1.0, 0.001)
	assert_lt(ImpactRules.jolt(s * 0.6, s), 0.4)
	assert_eq(ImpactRules.jolt(s, s), 0.0)
	assert_eq(ImpactRules.jolt(INF, s), 0.0)


func test_shake_is_small_for_small_trauma() -> void:
	var big := 0.0
	var small := 0.0
	for i in 50:
		var t := i * 0.013
		big = maxf(big, ImpactRules.shake_offset(1.0, t).length())
		small = maxf(small, ImpactRules.shake_offset(0.3, t).length())
	assert_eq(ImpactRules.shake_offset(0.0, 1.0), Vector3.ZERO)
	assert_lt(small, big * 0.15, "trauma²")
	assert_lt(big, ImpactRules.SHAKE_METRES * 1.5)

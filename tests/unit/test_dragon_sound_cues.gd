extends GutTest
## DragonSoundCues: which body sounds a dragon's state gives, frame by frame.

const DT := 1.0 / 60.0


func _run(c: DragonSoundCues, seconds: float) -> Dictionary:
	var counts := {}
	for i in int(round(seconds / DT)):
		for cue: Array in c.update(DT):
			counts[cue[0]] = int(counts.get(cue[0], 0)) + 1
	return counts


func _cues() -> DragonSoundCues:
	var c := DragonSoundCues.new()
	c.update(DT)  # first frame only remembers
	return c


func test_standing_still_is_silent() -> void:
	assert_eq(_run(_cues(), 3.0), {})


func test_existing_state_is_not_an_event() -> void:
	var c := DragonSoundCues.new()
	c.dead = true
	c.biting = true
	assert_eq(_run(c, 1.0), {}, "a dragon first seen dead does not groan")


func test_wing_beats_per_second_while_flapping_in_air() -> void:
	var c := _cues()
	c.mode = DragonMode.AIR
	c.flapping = true
	var n: int = _run(c, 4.0).get(DragonSoundCues.WING, 0)
	assert_almost_eq(n, int(4.0 * DragonAnimator.FLAP_RATE), 1)
	c.flapping = false
	assert_eq(_run(c, 2.0), {}, "gliding is silent")


func test_footfalls_four_a_stride_and_none_in_the_air() -> void:
	var c := _cues()
	c.speed = 6.0
	var n: int = _run(c, 5.0).get(DragonSoundCues.STEP, 0)
	var run := DragonGait.run_amount(6.0)
	var strides := 5.0 * DragonGait.stride_rate(6.0, DragonGait.DEFAULT_LEG, run)
	assert_almost_eq(n, int(strides * 4.0), 3)
	c.mode = DragonMode.AIR
	assert_false(_run(c, 2.0).has(DragonSoundCues.STEP))


func test_landing_thud_only_after_a_fall() -> void:
	var c := _cues()
	c.mode = DragonMode.AIR
	c.vertical_speed = -10.0
	_run(c, 0.2)
	c.mode = DragonMode.GROUND
	c.vertical_speed = 0.0
	var out := c.update(DT)
	assert_eq(out.size(), 1)
	assert_eq(out[0][0], DragonSoundCues.LAND)
	assert_almost_eq(out[0][1], 10.0 / 15.0, 0.01)
	c.mode = DragonMode.AIR
	c.vertical_speed = -1.0
	_run(c, 0.2)
	c.mode = DragonMode.GROUND
	assert_eq(c.update(DT), [], "a soft touchdown is silent")


func test_splash_going_into_water() -> void:
	var c := _cues()
	c.mode = DragonMode.AIR
	c.vertical_speed = -8.0
	c.update(DT)
	c.mode = DragonMode.SWIM
	assert_eq(c.update(DT)[0][0], DragonSoundCues.SPLASH)


func test_digging_and_eating_repeat() -> void:
	var c := _cues()
	c.digging = true
	assert_almost_eq(int(_run(c, 1.4).get(DragonSoundCues.DIG, 0)), int(ceil(1.4 / DragonSoundCues.DIG_EVERY)), 1)
	c.digging = false
	c.eating = true
	assert_almost_eq(int(_run(c, 1.8).get(DragonSoundCues.CHOMP, 0)), int(ceil(1.8 / DragonSoundCues.CHOMP_EVERY)), 1)


func test_bite_claw_display_and_death_once_per_start() -> void:
	var c := _cues()
	c.biting = true
	c.clawing = true
	c.displaying = true
	var got := _run(c, 0.5)
	assert_eq(got, {DragonSoundCues.BITE: 1, DragonSoundCues.CLAW: 1, DragonSoundCues.CALL: 1})
	c.biting = false
	c.update(DT)
	c.biting = true
	assert_eq(_run(c, 0.2), {DragonSoundCues.BITE: 1}, "a second bite snaps again")
	c.dead = true
	assert_eq(_run(c, 1.0), {DragonSoundCues.DEATH: 1}, "a dead dragon only groans once")


func test_hurt_grunt_from_health() -> void:
	var c := _cues()
	c.health = 100.0
	c.update(DT)
	c.health = 99.9
	assert_eq(c.update(DT), [], "a scratch is silent")
	c.health = 80.0
	var out := c.update(DT)
	assert_eq(out[0][0], DragonSoundCues.HURT)
	c.health = 70.0
	assert_eq(c.update(DT), [], "not again within HURT_EVERY")
	var unknown := _cues()
	unknown.health = -1.0
	assert_eq(_run(unknown, 0.5), {})


func test_breath_roars_while_held() -> void:
	var c := _cues()
	c.breathing = true
	var n: int = _run(c, 1.5).get(DragonSoundCues.BREATH, 0)
	assert_almost_eq(n, int(1.5 / DragonSoundCues.BREATH_EVERY), 1)
	c.breathing = false
	assert_eq(_run(c, 1.0), {}, "silent once it stops")
	c.breathing = true
	c.dead = true
	assert_false(_run(c, 1.0).has(DragonSoundCues.BREATH), "a dead dragon does not breathe")


func test_egg_only_knocks_while_rocked() -> void:
	var c := _cues()
	c.egg = true
	c.speed = 5.0
	assert_eq(_run(c, 1.0), {})
	c.wobbling = true
	assert_almost_eq(int(_run(c, 2.0).get(DragonSoundCues.KNOCK, 0)), 4, 1)


func test_phase_crossing() -> void:
	assert_true(DragonSoundCues._crossed(1.0, 2.0, PI * 0.5))
	assert_false(DragonSoundCues._crossed(2.0, 3.0, PI * 0.5))
	assert_true(DragonSoundCues._crossed(6.0, 0.2, 0.1), "across the wrap")
	assert_false(DragonSoundCues._crossed(6.0, 0.2, 3.0))

extends GutTest
## The time menu's rules: pause, play, x2/x4/x8, singleplayer only; and the
## clock runs at time scale × speed.


func test_starts_playing_at_normal_speed() -> void:
	var c := TimeControl.new()
	assert_false(c.paused)
	assert_eq(c.speed, 1.0)
	assert_eq(c.label(), "x1")


func test_play_picks_the_nearest_allowed_speed_and_unpauses() -> void:
	var c := TimeControl.new()
	c.pause()
	c.play(4.0)
	assert_false(c.paused)
	assert_eq(c.speed, 4.0)
	c.play(5.0)
	assert_eq(c.speed, 4.0)
	c.play(100.0)
	assert_eq(c.speed, 8.0)
	c.play(0.2)
	assert_eq(c.speed, 1.0)


func test_pause_keeps_the_speed() -> void:
	var c := TimeControl.new()
	c.play(8.0)
	c.toggle_pause()
	assert_true(c.paused)
	assert_eq(c.label(), "Paused")
	c.toggle_pause()
	assert_false(c.paused)
	assert_eq(c.speed, 8.0)


func test_faster_and_slower_step_and_stop_at_the_ends() -> void:
	var c := TimeControl.new()
	for expected: float in [2.0, 4.0, 8.0, 8.0]:
		c.faster()
		assert_eq(c.speed, expected)
	for expected: float in [4.0, 2.0, 1.0, 1.0]:
		c.slower()
		assert_eq(c.speed, expected)


func test_console_words() -> void:
	var c := TimeControl.new()
	assert_true(c.apply_word("pause"))
	assert_true(c.paused)
	assert_true(c.apply_word("2"))
	assert_eq(c.label(), "x2")
	assert_true(c.apply_word("faster"))
	assert_eq(c.speed, 4.0)
	assert_true(c.apply_word("play"))
	assert_eq(c.speed, 1.0)
	assert_false(c.apply_word("sideways"))


func test_only_singleplayer_may_control_time() -> void:
	assert_true(TimeControl.allowed(NetConfig.Mode.SINGLEPLAYER))
	assert_false(TimeControl.allowed(NetConfig.Mode.HOST))
	assert_false(TimeControl.allowed(NetConfig.Mode.CLIENT))
	assert_false(TimeControl.allowed(NetConfig.Mode.DEDICATED))


func test_clock_runs_at_time_scale_times_speed() -> void:
	var clock := WorldClock.new(0.0)
	clock.time_scale = 2.0
	clock.speed = 4.0
	assert_eq(clock.rate(), 8.0)
	clock.advance(WorldClock.DEFAULT_DAY_LENGTH / 16.0)
	assert_almost_eq(clock.hour(), 12.0, 0.0001)


func test_growth_is_faster_at_a_higher_rate() -> void:
	var day := 1200.0
	var normal := GrowthRules.age_step(1.0, 1.0, 1.0, day)
	assert_almost_eq(GrowthRules.age_step(1.0, 8.0, 1.0, day), normal * 8.0, 0.000001)

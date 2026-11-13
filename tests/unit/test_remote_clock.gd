extends GutTest


func test_first_observation_sets_offset() -> void:
	var c := RemoteClock.new()
	assert_false(c.is_started())
	c.observe(1000, 50)
	assert_true(c.is_started())
	assert_eq(c.to_local(1000), 50.0)
	assert_eq(c.to_local(1010), 60.0)


func test_jitter_is_smoothed() -> void:
	var c := RemoteClock.new()
	c.observe(1000, 50)
	c.observe(1003, 58)  # arrived 5 ticks late
	assert_almost_eq(c.offset, -950.0 + 5.0 * RemoteClock.SMOOTHING, 0.0001)


func test_steady_drift_is_followed() -> void:
	var c := RemoteClock.new()
	c.observe(0, 0)
	for i in 200:
		c.observe(i, i + 10)
	assert_almost_eq(c.offset, 10.0, 0.01)


func test_big_jump_snaps() -> void:
	var c := RemoteClock.new()
	c.observe(1000, 50)
	c.observe(1001, 51 + 100)
	assert_eq(c.offset, -850.0)

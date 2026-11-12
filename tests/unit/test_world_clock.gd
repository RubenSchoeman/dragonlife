extends GutTest


func test_starts_at_the_given_hour_on_day_zero() -> void:
	var c := WorldClock.new(8.0)
	assert_almost_eq(c.hour(), 8.0, 0.0001)
	assert_eq(c.day(), 0)


func test_a_full_day_takes_day_length_seconds() -> void:
	var c := WorldClock.new(0.0)
	c.advance(WorldClock.DEFAULT_DAY_LENGTH * 0.5)
	assert_almost_eq(c.hour(), 12.0, 0.0001)
	c.advance(WorldClock.DEFAULT_DAY_LENGTH * 0.5 + 1.0)
	assert_eq(c.day(), 1)
	assert_almost_eq(c.hour(), 24.0 / WorldClock.DEFAULT_DAY_LENGTH, 0.0001)


func test_time_scale() -> void:
	var c := WorldClock.new(0.0)
	c.time_scale = 10.0
	c.advance(60.0)
	assert_almost_eq(c.hour(), 12.0, 0.0001)
	c.time_scale = 0.0
	c.advance(1000.0)
	assert_almost_eq(c.hour(), 12.0, 0.0001)


func test_set_hour_only_moves_forward() -> void:
	var c := WorldClock.new(8.0)
	c.set_hour(12.0)
	assert_almost_eq(c.hour(), 12.0, 0.0001)
	assert_eq(c.day(), 0)
	c.set_hour(6.0)
	assert_almost_eq(c.hour(), 6.0, 0.0001)
	assert_eq(c.day(), 1, "going to an earlier hour lands on the next day")


func test_sun_height_and_daylight() -> void:
	var c := WorldClock.new(12.0)
	assert_almost_eq(c.sun_height(), 1.0, 0.0001)
	assert_almost_eq(c.daylight(), 1.0, 0.0001)
	assert_false(c.is_night())
	c.set_hour(0.0)
	assert_almost_eq(c.sun_height(), -1.0, 0.0001)
	assert_almost_eq(c.daylight(), 0.0, 0.0001)
	assert_true(c.is_night())
	c.set_hour(6.0)
	assert_almost_eq(c.sun_height(), 0.0, 0.0001)

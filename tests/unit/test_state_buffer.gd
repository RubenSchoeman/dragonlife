extends GutTest


func _at(x: float) -> DragonState:
	var s := DragonState.new()
	s.position = Vector3(x, 0, 0)
	s.velocity = Vector3(60, 0, 0)  # one metre per tick at 60 ticks/s
	return s


func test_empty_gives_null() -> void:
	assert_null(StateBuffer.new().sample(5.0))


func test_interpolates_between_stamps() -> void:
	var b := StateBuffer.new()
	b.push(10.0, _at(0.0))
	b.push(13.0, _at(3.0))
	b.push(16.0, _at(9.0))
	assert_almost_eq(b.sample(11.5).position.x, 1.5, 0.0001)
	assert_almost_eq(b.sample(14.5).position.x, 6.0, 0.0001)
	assert_eq(b.sample(2.0).position.x, 0.0, "before the first: hold the first")


func test_extrapolates_a_little_then_stops() -> void:
	var b := StateBuffer.new()
	b.push(10.0, _at(0.0))
	assert_almost_eq(b.sample(14.0).position.x, 4.0, 0.0001, "carries on along its velocity")
	assert_almost_eq(b.sample(100.0).position.x, StateBuffer.MAX_EXTRAPOLATE_TICKS, 0.0001, "but not forever")


func test_ignores_old_or_repeated_stamps() -> void:
	var b := StateBuffer.new()
	b.push(10.0, _at(0.0))
	b.push(9.0, _at(50.0))
	b.push(10.0, _at(50.0))
	assert_eq(b.size(), 1)


func test_drop_before_keeps_what_is_needed() -> void:
	var b := StateBuffer.new()
	for i in 5:
		b.push(float(i * 3), _at(float(i)))
	b.drop_before(7.0)
	assert_eq(b.size(), 3, "keeps the stamp at 6 so tick 7 can still be sampled")
	assert_almost_eq(b.sample(7.0).position.x, 2.0 + 1.0 / 3.0, 0.0001)
	b.drop_before(1000.0)
	assert_eq(b.size(), 2, "never drops below two")


func test_capacity_is_bounded() -> void:
	var b := StateBuffer.new()
	for i in StateBuffer.CAPACITY + 10:
		b.push(float(i), _at(0.0))
	assert_eq(b.size(), StateBuffer.CAPACITY)

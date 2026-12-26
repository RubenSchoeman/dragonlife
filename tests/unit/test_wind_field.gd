extends GutTest
## WindField: deterministic from the seed, bounded, smooth.


func test_same_seed_same_wind() -> void:
	var a := WindField.new(7)
	var b := WindField.new(7)
	for t in [0.0, 13.5, 600.0, 86400.0]:
		assert_eq(a.at(t), b.at(t))


func test_seeds_differ() -> void:
	assert_ne(WindField.new(1).at(0.0), WindField.new(2).at(0.0))


func test_strength_in_range_and_smooth() -> void:
	var w := WindField.new(3)
	var last := w.at(0.0)
	var lo := INF
	var hi := -INF
	for i in range(1, 3000):
		var t := i * 0.5
		var v := w.at(t)
		lo = minf(lo, v.length())
		hi = maxf(hi, v.length())
		assert_lt(v.distance_to(last), 0.05, "no jumps (%.1f s)" % t)
		last = v
	assert_true(lo >= WindField.STRENGTH_MIN - 0.0001 and hi <= WindField.STRENGTH_MAX + 0.0001)
	assert_gt(hi - lo, 0.2, "the wind rises and falls")


func test_direction_wanders_round_the_prevailing() -> void:
	var w := WindField.new(5)
	var a0 := w.angle(0.0)
	var most := 0.0
	for i in 2000:
		most = maxf(most, absf(angle_difference(a0, w.angle(i * 1.0))))
	assert_between(most, 0.2, 2.0, "turns, but stays near its prevailing direction")


func test_gusts_travel_along_the_wind() -> void:
	var w := Vector2(0.5, 0.0)
	var g0 := WindField.gust(w, Vector2(0, 0), 0.0)
	# The same gust is downwind a second later.
	assert_almost_eq(WindField.gust(w, Vector2(WindField.GUST_SPEED, 0), 1.0), g0, 0.15)
	assert_almost_eq(WindField.gust(w, Vector2(0, 50), 0.0), g0, 0.0001, "the same across the wind")
	for i in 100:
		assert_between(WindField.gust(w, Vector2(i * 3.1, 0), i * 0.7), 0.35, 1.5)

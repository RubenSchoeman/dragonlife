extends GutTest
## Weather (docs/design/clouds.md, "Weather"): WeatherState spells, blends,
## overrides, save/sync round trip; WeatherMix.


func _state(seed_n: int = 5) -> WeatherState:
	return WeatherState.new(seed_n, ContentRegistry.all("weather"))


func test_content_has_the_kinds() -> void:
	for id in [&"clear", &"fair", &"cloudy", &"overcast", &"rain"]:
		assert_not_null(ContentRegistry.get_def("weather", id), "weather %s" % id)
	var rain := ContentRegistry.get_def("weather", &"rain") as WeatherDef
	assert_gt(rain.rain, 0.5)
	assert_gt(rain.overcast, 0.5)


func test_same_seed_same_weather() -> void:
	var a := _state(3)
	var b := _state(3)
	var differs := 0
	var c := _state(4)
	for i in 200:
		assert_eq(a.spell_def(i), b.spell_def(i))
		if a.spell_def(i) != c.spell_def(i):
			differs += 1
	assert_gt(differs, 40, "another seed, other weather")


func test_every_kind_comes_and_fair_is_most_common() -> void:
	var w := _state(1)
	var count := {}
	for i in 2000:
		var id := w.spell_def(i).id
		count[id] = int(count.get(id, 0)) + 1
	gut.p("spells over 2000: %s" % count)
	for d: WeatherDef in w.defs():
		if d.weight > 0.0:
			assert_true(count.has(d.id), "%s comes" % d.id)
	for id: StringName in count:
		assert_lte(int(count[id]), int(count[&"fair"]), "fair is the most common")


func test_spells_blend_smoothly() -> void:
	var w := _state(2)
	var last := w.auto_mix(0.0)
	var step := w.hours(0.05)
	for i in int(w.hours(WeatherState.SPELL_HOURS * 12) / step):
		var m := w.auto_mix(i * step)
		assert_lt(absf(m.rain - last.rain), 0.15, "no jump in rain")
		assert_lt(absf(m.overcast - last.overcast), 0.15, "no jump in overcast")
		assert_lt(absf(m.cover - last.cover), 0.2, "no jump in cover")
		last = m


func test_override_sets_blends_and_ends() -> void:
	var w := _state(2)
	var now := w.hours(30.0)
	assert_true(w.set_override(&"rain", now, 3.0, 0.0))
	assert_false(w.set_override(&"snowstorm", now))
	assert_eq(w.current_id(now + 1.0), &"rain")
	assert_almost_eq(w.mix_at(now + 1.0).rain, 1.0, 0.001, "rain at once")
	assert_true(w.is_overridden(now + w.hours(2.9)))
	assert_false(w.is_overridden(now + w.hours(3.1)))
	var after := now + w.hours(3.0 + WeatherState.BLEND_HOURS + 0.01)
	assert_eq(w.mix_at(after).rain, w.auto_mix(after).rain, "back to the spells after it ends")


func test_override_blends_in() -> void:
	var w := _state(2)
	var now := w.hours(30.0)
	var before := w.mix_at(now)
	w.set_override(&"overcast", now, INF, w.hours(1.0))
	assert_almost_eq(w.mix_at(now).overcast, before.overcast, 0.001)
	var half := w.mix_at(now + w.hours(0.5)).overcast
	assert_between(half, minf(before.overcast, 1.0) - 0.001, 1.0, "half way")
	assert_almost_eq(w.mix_at(now + w.hours(1.0)).overcast, 1.0, 0.001)
	assert_true(w.is_overridden(now + w.hours(500.0)), "until weather auto")
	w.clear_override(now + w.hours(2.0))
	assert_false(w.is_overridden(now + w.hours(2.1)))


func test_round_trip() -> void:
	var w := _state(2)
	var now := w.hours(10.0)
	w.set_override(&"rain", now, 4.0)
	var copy := _state(2)
	copy.from_dict(w.to_dict())
	for t in [now, now + w.hours(0.2), now + w.hours(3.0), now + w.hours(4.5), now + w.hours(9.0)]:
		assert_almost_eq(copy.mix_at(t).rain, w.mix_at(t).rain, 0.0001)
	var empty := _state(2)
	empty.from_dict({})
	assert_eq(empty.override_id, &"")
	assert_eq(_state(2).to_dict(), {})


func test_mix_lerp_and_kinds() -> void:
	var a := WeatherMix.of(ContentRegistry.get_def("weather", &"fair") as WeatherDef)
	var b := WeatherMix.of(ContentRegistry.get_def("weather", &"rain") as WeatherDef)
	var m := a.lerp(b, 0.5)
	assert_almost_eq(m.rain, 0.5, 0.001)
	assert_almost_eq(m.kind(&"cumulus"), 0.5, 0.001, "rain has no cumulus; half way, half")
	assert_eq(m.kind(&"nothing_named"), 1.0)
	var back := WeatherMix.from_dict(m.to_dict())
	assert_almost_eq(back.kind(&"cumulus"), 0.5, 0.001)

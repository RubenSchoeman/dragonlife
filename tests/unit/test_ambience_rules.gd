extends GutTest
## AmbienceRules: wind by the air past the ear (breeze, rush, howl), water nearness, caves, and how
## often wildlife calls by biome, daylight and place. Also the content:
## every biome's calls exist, the loops loop.


func _biome(day: Dictionary, day_rate: float, night: Dictionary, night_rate: float) -> BiomeDef:
	var b := BiomeDef.new()
	b.id = &"test"
	b.day_calls = day
	b.day_call_rate = day_rate
	b.night_calls = night
	b.night_call_rate = night_rate
	return b


func test_wind_is_the_air_past_the_ear() -> void:
	var wind := Vector3(8.0, 0.0, 0.0)
	assert_almost_eq(AmbienceRules.air_speed(Vector3.ZERO, wind), 8.0, 0.001, "standing in the wind: its speed")
	assert_almost_eq(AmbienceRules.air_speed(wind, wind), 0.0, 0.001, "drifting with it: still air")
	assert_almost_eq(AmbienceRules.air_speed(Vector3(-20.0, 0.0, 0.0), wind), 28.0, 0.001, "flying into it: both")


func test_calm_is_near_silent_and_speed_is_loud() -> void:
	assert_eq(AmbienceRules.breeze(1.0, 0.0), 0.0, "still air is silent")
	assert_eq(AmbienceRules.rush(1.0, 0.0), 0.0)
	assert_lt(AmbienceRules.breeze(3.0, 0.0), 0.05, "a light breeze is only a breath")
	assert_almost_eq(AmbienceRules.breeze(30.0, 0.0), AmbienceRules.BREEZE_MAX, 0.001)
	assert_eq(AmbienceRules.rush(10.0, 0.0), 0.0, "running makes no rush")
	assert_gt(AmbienceRules.rush(38.0, 0.0), 0.75, "a dive rushes")
	assert_lt(AmbienceRules.rush(20.0, 0.0), AmbienceRules.rush(38.0, 0.0), "faster is louder")
	assert_lt(AmbienceRules.rush_pitch(15.0), AmbienceRules.rush_pitch(40.0), "and higher")
	assert_lt(AmbienceRules.breeze_pitch(2.0), AmbienceRules.breeze_pitch(15.0))


func test_the_howl_follows_the_wind_not_the_flight() -> void:
	assert_eq(AmbienceRules.howl(3.0, 0.0, 0.0), 0.0, "fair weather does not howl")
	assert_gt(AmbienceRules.howl(20.0, 0.0, 0.0), 0.9, "a gale howls")
	assert_almost_eq(AmbienceRules.howl(0.0, 1.0, 0.0), AmbienceRules.HOWL_STORM, 0.001, "a storm's lull still moans")
	assert_lt(AmbienceRules.howl_pitch(8.0), AmbienceRules.howl_pitch(25.0), "a gust whistles higher")


func test_wind_is_less_low_down_and_gone_in_caves() -> void:
	assert_almost_eq(AmbienceRules.exposure(0.0, 0.0), AmbienceRules.WIND_GROUND, 0.001, "sheltered on the ground")
	assert_almost_eq(AmbienceRules.exposure(100.0, 0.0), 1.0, 0.001, "all of it high up")
	assert_eq(AmbienceRules.exposure(100.0, AmbienceRules.CAVE_WIND_GONE), 0.0, "none half way into a cave")
	assert_lt(AmbienceRules.shelter(0.25), 0.6, "fading at the cave's mouth")
	for cave in [AmbienceRules.CAVE_WIND_GONE, 1.0]:
		assert_eq(AmbienceRules.breeze(40.0, cave), 0.0, "no breeze in a cave")
		assert_eq(AmbienceRules.rush(40.0, cave), 0.0, "no rush in a cave, even flying a tunnel")
		assert_eq(AmbienceRules.howl(30.0, 1.0, cave), 0.0, "no storm in a cave")


func test_water_nearness() -> void:
	# Sea for x < 0 (10 m deep), land beyond.
	var depth := func(x: float, _z: float) -> float: return 10.0 if x < 0.0 else 0.0
	var on := AmbienceRules.water_nearness(depth, Vector3(-5.0, 0.0, 0.0))
	var shore := AmbienceRules.water_nearness(depth, Vector3(5.0, 1.0, 0.0))
	var inland := AmbienceRules.water_nearness(depth, Vector3(50.0, 5.0, 0.0))
	var far := AmbienceRules.water_nearness(depth, Vector3(200.0, 5.0, 0.0))
	var high := AmbienceRules.water_nearness(depth, Vector3(-5.0, 300.0, 0.0))
	assert_almost_eq(on, 1.0, 0.001, "on the water")
	assert_gt(shore, 0.4, "on the shore (%.2f)" % shore)
	assert_gt(shore, inland, "quieter inland")
	assert_gt(inland, 0.0, "still heard 50 m inland (%.2f)" % inland)
	assert_eq(far, 0.0, "not 200 m inland")
	assert_eq(high, 0.0, "not 300 m above it")
	var dry := func(_x: float, _z: float) -> float: return 0.0
	assert_eq(AmbienceRules.water_nearness(dry, Vector3.ZERO), 0.0, "no water, no sound")
	var puddle := func(_x: float, _z: float) -> float: return 0.2
	assert_eq(AmbienceRules.water_nearness(puddle, Vector3.ZERO), 0.0, "a puddle is silent")
	# A small pond is quieter than the sea at the same distance.
	var pond := func(x: float, z: float) -> float: return 3.0 if Vector2(x - 30.0, z).length() < 5.0 else 0.0
	assert_lt(AmbienceRules.water_nearness(pond, Vector3(0.0, 1.0, 0.0)),
			AmbienceRules.water_nearness(func(x: float, _z: float) -> float: return 3.0 if x > 15.0 else 0.0, Vector3(0.0, 1.0, 0.0)))
	assert_eq(AmbienceRules.water(0.8, 1.0), 0.0, "a cave shuts it out")


func test_cave() -> void:
	assert_eq(AmbienceRules.cave(0.5, 1.0), 0.0, "on the surface is no cave")
	assert_eq(AmbienceRules.cave(5.0, 0.2), 0.0, "an open pit is no cave")
	assert_almost_eq(AmbienceRules.cave(5.0, 0.9), 1.0, 0.001, "closed in below ground")
	var half := AmbienceRules.cave(5.0, 0.55)
	assert_true(half > 0.2 and half < 0.8, "the mouth is in between (%.2f)" % half)


func test_call_rates_by_day_night_cave_and_height() -> void:
	var b := _biome({&"bird_chirp": 1.0}, 12.0, {&"crickets": 1.0}, 6.0)
	var noon := AmbienceRules.call_rates(b, 1.0, 0.0, 0.0)
	assert_almost_eq(float(noon["day"]), 0.2, 0.0001, "12 a minute by day")
	assert_eq(float(noon["night"]), 0.0, "no crickets at noon")
	var midnight := AmbienceRules.call_rates(b, 0.0, 0.0, 0.0)
	assert_eq(float(midnight["day"]), 0.0, "no birds at midnight")
	assert_almost_eq(float(midnight["night"]), 0.1, 0.0001, "6 a minute at night")
	var dusk := AmbienceRules.call_rates(b, 0.5, 0.0, 0.0)
	assert_true(float(dusk["day"]) > 0.0 and float(dusk["night"]) > 0.0, "both at dusk")
	var cave := AmbienceRules.call_rates(b, 1.0, 1.0, 0.0)
	assert_eq(float(cave["day"]), 0.0, "no birds in a cave")
	assert_false(cave.has("drip"), "no drips (play-test 2026-11-15)")
	var high := AmbienceRules.call_rates(b, 1.0, 0.0, 200.0)
	assert_eq(float(high["day"]), 0.0, "high in the sky, no birds")
	var silent := AmbienceRules.call_rates(_biome({}, 10.0, {}, 10.0), 1.0, 0.0, 0.0)
	assert_eq(float(silent["day"]) + float(silent["night"]), 0.0, "a biome with no calls is silent")
	assert_eq(float(AmbienceRules.call_rates(null, 1.0, 0.0, 0.0)["day"]), 0.0, "no biome, no calls")


func test_echo_and_the_world_outside_a_cave() -> void:
	assert_eq(AmbienceRules.echo(0.0), 0.0, "no echo outside")
	assert_almost_eq(AmbienceRules.echo(1.0), AmbienceRules.ECHO_WET, 0.0001, "full echo deep in")
	assert_almost_eq(AmbienceRules.echo(0.5), AmbienceRules.ECHO_WET * 0.5, 0.0001)
	assert_true(AmbienceRules.is_outside(-3.0), "above the land is outside")
	assert_true(AmbienceRules.is_outside(0.5), "just under the surface is outside")
	assert_false(AmbienceRules.is_outside(5.0), "deep under it is in a cave")
	assert_eq(AmbienceRules.outside_gain(0.0, -2.0, 40.0), 1.0, "outside, everything is heard")
	assert_eq(AmbienceRules.outside_gain(1.0, -2.0, 40.0), 0.0, "deep in a cave, nothing outside is heard")
	assert_almost_eq(AmbienceRules.outside_gain(0.4, -2.0, 40.0), 0.6, 0.0001, "it fades going in")
	assert_eq(AmbienceRules.outside_gain(1.0, 6.0, 40.0), 1.0, "a source in the cave too is heard")
	assert_eq(AmbienceRules.outside_gain(1.0, -2.0, 5.0), 1.0, "a source close by is heard")


func test_next_wait_and_pick() -> void:
	assert_eq(AmbienceRules.next_wait(0.0, 0.5), INF)
	# The mean of many waits is about 1 / rate.
	var total := 0.0
	for i in 1000:
		total += AmbienceRules.next_wait(0.5, (i + 0.5) / 1000.0)
	assert_almost_eq(total / 1000.0, 2.0, 0.1)
	var calls := {&"a": 1.0, &"b": 3.0}
	assert_eq(AmbienceRules.pick(calls, 0.1), &"a")
	assert_eq(AmbienceRules.pick(calls, 0.3), &"b")
	assert_eq(AmbienceRules.pick(calls, 1.0), &"b")
	assert_eq(AmbienceRules.pick({}, 0.5), &"")
	var off := AmbienceRules.call_offset(0.25, 1.0)
	assert_almost_eq(off.length(), AmbienceRules.CALL_FAR, 0.01)
	assert_eq(off.y, 0.0)
	assert_eq(AmbienceRules.level_db(0.0, -6.0), -80.0)
	assert_almost_eq(AmbienceRules.level_db(1.0, -6.0), -6.0, 0.001)
	assert_almost_eq(AmbienceRules.level_db(0.5, 0.0), -6.02, 0.01)


func test_content() -> void:
	for id: StringName in [AmbienceRules.WIND, AmbienceRules.WATER]:
		var def := SoundDef.load_by_id(id)
		assert_not_null(def, "content/sounds/%s.tres" % id)
		if def != null:
			assert_true(def.loop, "%s loops" % id)
	var with_birds := 0
	var with_night := 0
	for b: BiomeDef in ContentRegistry.all("biomes"):
		with_birds += 1 if b.day_call_rate > 0.0 and not b.day_calls.is_empty() else 0
		with_night += 1 if b.night_call_rate > 0.0 and not b.night_calls.is_empty() else 0
	assert_gt(with_birds, 4, "most biomes have day calls")
	assert_gt(with_night, 3, "most biomes have night calls")
	assert_eq(ContentRegistry.problems(), PackedStringArray())
	# The registry catches an unknown call.
	var bad := _biome({&"nope": 1.0}, 1.0, {}, 0.0)
	assert_false(SoundDef.exists(bad.day_calls.keys()[0]))


func test_rain_is_soft_and_muffled_in_a_cave() -> void:
	assert_eq(AmbienceRules.rain(0.0, 0.0), 0.0)
	assert_almost_eq(AmbienceRules.rain(1.0, 0.0), AmbienceRules.RAIN_MAX, 0.001, "full rain is a soft patter")
	assert_lt(AmbienceRules.rain(0.2, 0.0), AmbienceRules.rain(1.0, 0.0), "a drizzle is softer")
	assert_between(AmbienceRules.rain(1.0, 1.0), 0.03, 0.2, "muffled, not silent")
	assert_lt(AmbienceRules.rain_pitch(1.0), AmbienceRules.rain_pitch(0.0), "and duller")
	assert_almost_eq(AmbienceRules.rain(1.0, 1.0, 3.0), AmbienceRules.rain(1.0, 1.0), 0.001, "heard at the mouth")
	assert_eq(AmbienceRules.rain(1.0, 1.0, 40.0), 0.0, "not deep in")
	assert_eq(AmbienceRules.rain_heavy(1.0, 1.0, 1.0, 40.0), 0.0)


func test_only_a_storm_pours() -> void:
	assert_eq(AmbienceRules.rain_heavy(1.0, 0.0, 0.0), 0.0, "plain rain has no downpour")
	assert_almost_eq(AmbienceRules.rain_heavy(1.0, 1.0, 0.0), AmbienceRules.RAIN_HEAVY_MAX, 0.001, "deep in a storm it pours")
	assert_eq(AmbienceRules.rain_heavy(0.0, 1.0, 0.0), 0.0, "no rain, no downpour")
	assert_lt(AmbienceRules.rain_heavy(1.0, 1.0, 1.0), 0.1, "barely heard in a cave")

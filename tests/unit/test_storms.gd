extends GutTest
## Storms (docs/design/storms.md): StormState (path, strength, start near a
## player, stop, dict round trip), StormRules (when one starts, strikes,
## who is struck), the save migration.


func _def() -> StormDef:
	return ContentRegistry.get_def("storms", &"thunderstorm") as StormDef


func _rng(n: int = 7) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = n
	return r


func _storm_here(at := Vector2(100.0, -200.0), now := 1000.0) -> StormState:
	var s := StormState.new()
	s.begin_at(_def(), at, now, _rng(), 30.0)
	return s


func test_content() -> void:
	var d := _def()
	assert_not_null(d)
	assert_gt(d.length, 2.0 * d.edge)
	assert_gt(d.width, 2.0 * d.edge)
	for kind in [d.shelf, d.tower, d.scud]:
		assert_not_null(ContentRegistry.get_def("clouds", kind), "cloud kind %s" % kind)


func test_no_storm_is_nothing() -> void:
	var s := StormState.new()
	assert_false(s.active())
	assert_false(s.is_on(0.0))
	assert_eq(s.strength_at(Vector2.ZERO, 0.0), 0.0)
	assert_eq(s.to_dict(), {})


func test_middle_moves_with_the_clock() -> void:
	var s := _storm_here(Vector2.ZERO, 0.0)
	var c := s.centre_at(100.0)
	assert_almost_eq(c.length(), s.speed * 100.0, 0.01)
	assert_almost_eq(c.angle(), s.angle, 0.001)
	# Local x is along the travel, the front ahead.
	var ahead := c + s.direction() * 500.0
	assert_almost_eq(s.to_local(ahead, 100.0).x, 500.0, 0.01)
	assert_almost_eq(s.to_local(ahead, 100.0).y, 0.0, 0.01)
	var w := s.to_world(Vector3(300.0, 50.0, -700.0), 100.0)
	var back := s.to_local(Vector2(w.x, w.z), 100.0)
	assert_almost_eq(back.x, 300.0, 0.01)
	assert_almost_eq(back.y, -700.0, 0.01)


func test_strength_inside_rim_and_outside() -> void:
	var s := _storm_here(Vector2.ZERO, 0.0)
	var t := 200.0  # grown in
	var c := s.centre_at(t)
	assert_almost_eq(s.strength_at(c, t), 1.0, 0.001, "full in the middle")
	var side := Vector2(-s.direction().y, s.direction().x)
	var at_rim := c + side * (s.width * 0.5 - s.def.edge * 0.5)
	var st := s.strength_at(at_rim, t)
	assert_between(st, 0.05, 0.95, "partial in the rim (%.2f)" % st)
	assert_eq(s.strength_at(c + side * (s.width * 0.5 + 10.0), t), 0.0, "nothing outside")
	assert_eq(s.strength_at(c + s.direction() * (s.length * 0.5 + 10.0), t), 0.0, "nothing ahead of the front")
	assert_almost_eq(s.distance_to(c, t), 0.0, 0.01)
	assert_almost_eq(s.distance_to(c + side * (s.width * 0.5 + 300.0), t), 300.0, 0.5)


func test_ramp_grows_and_dies() -> void:
	var s := _storm_here(Vector2.ZERO, 0.0)
	assert_eq(s.ramp(0.0), 0.0)
	assert_between(s.ramp(15.0), 0.1, 0.9)
	assert_almost_eq(s.ramp(100.0), 1.0, 0.001)
	assert_lt(s.ramp(s.end_time() - 5.0), 0.1)
	assert_eq(s.ramp(s.end_time() + 1.0), 0.0)
	assert_false(s.is_on(s.end_time() + 1.0))


func test_starts_far_from_a_player_and_heads_near() -> void:
	var d := _def()
	var crossed := 0
	for i in 40:
		var s := StormState.new()
		var near := Vector2(500.0, 900.0)
		s.begin_near(d, near, 50.0, _rng(i))
		assert_almost_eq(s.centre_at(50.0).distance_to(near), d.spawn_distance, 0.5, "starts the spawn distance away")
		assert_eq(s.strength_at(near, 50.0 + d.grow_seconds), 0.0, "not on the player at first")
		var off := absf(angle_difference(s.angle, (near - s.origin).angle()))
		assert_lte(off, d.aim_spread + 0.001, "heads near the player")
		# Its closest pass over its life.
		var best := INF
		var t := 50.0
		while t < s.end_time():
			best = minf(best, s.distance_to(near, t))
			t += 20.0
		if best == 0.0:
			crossed += 1
	assert_gt(crossed, 30, "most storms cross the player's spot (%d of 40)" % crossed)


func test_stop_dies_away() -> void:
	var s := _storm_here(Vector2.ZERO, 0.0)
	s.stop(300.0)
	assert_almost_eq(s.end_time(), 300.0 + s.def.fade_seconds, 0.01)
	assert_true(s.is_on(310.0))
	s.clear()
	assert_false(s.active())
	assert_almost_eq(s.last_end, 300.0 + 120.0, 0.01)


func test_dict_round_trip() -> void:
	var s := _storm_here(Vector2(10.0, 20.0), 5.0)
	s.last_end = 1.0
	var d := s.to_dict()
	var copy := StormState.new()
	copy.from_dict(JSON.parse_string(JSON.stringify(d)))
	assert_eq(copy.def, s.def)
	assert_eq(copy.storm_seed, s.storm_seed)
	assert_almost_eq(copy.angle, s.angle, 0.0001)
	assert_eq(copy.centre_at(400.0), s.centre_at(400.0))
	assert_almost_eq(copy.last_end, 1.0, 0.0001)
	var empty := StormState.new()
	empty.from_dict({"id": "no_such_storm"})
	assert_false(empty.active(), "an unknown kind is no storm")


func test_when_storms_start() -> void:
	var defs := ContentRegistry.all("storms")
	var c := StormRules.start_chance(defs, 1.0)
	assert_almost_eq(c, _def().per_day / 24.0, 0.0001, "per_day spread over the hourly looks")
	assert_eq(StormRules.start_chance(defs, 0.0), 0.0, "ratio 0: never on their own")
	var s := StormState.new()
	assert_true(StormRules.may_start(s, 100.0, 1200.0, 1))
	assert_false(StormRules.may_start(s, 100.0, 1200.0, 0), "not without players")
	s.last_end = 50.0
	assert_false(StormRules.may_start(s, 100.0, 1200.0, 1), "quiet for a day after one")
	assert_true(StormRules.may_start(s, 50.0 + 1200.0, 1200.0, 1))
	var on := _storm_here(Vector2.ZERO, 0.0)
	assert_false(StormRules.may_start(on, 10.0, 1200.0, 1), "one at a time")
	assert_eq(StormRules.pick_def(defs, 0.5), _def())


func test_strikes_due() -> void:
	var d := _def()
	var total := 0
	var r := _rng(3)
	for i in 600:
		total += StormRules.strikes_due(d, 1.0, r.randf())
	assert_almost_eq(float(total), d.strikes_per_minute * 10.0, d.strikes_per_minute * 2.0, "about the rate over 10 minutes")


func test_ground_struck_air_passed_through() -> void:
	var d := _def()
	var at := Vector3(0.0, 20.0, 0.0)
	assert_true(StormRules.is_struck(d, at, Vector3(3.0, 20.0, 0.0), 1.5, false), "standing near: struck")
	assert_false(StormRules.is_struck(d, at, Vector3(3.0, 20.0, 0.0), 1.5, true), "flying: passes through")
	assert_false(StormRules.is_struck(d, at, Vector3(30.0, 20.0, 0.0), 1.5, false), "far: missed")
	assert_false(StormRules.is_struck(d, at, Vector3(0.0, 60.0, 0.0), 1.5, false), "high on a cliff above: missed")


func test_strike_points_are_in_the_storm() -> void:
	var s := _storm_here(Vector2.ZERO, 0.0)
	var r := _rng(9)
	for i in 50:
		var p := StormRules.random_point(s, 200.0, r)
		assert_ne(p, Vector2.INF)
		assert_gte(s.strength_at(p, 200.0), StormRules.STRIKE_STRENGTH)
		var q := StormRules.aim_near(s.def, Vector2(5.0, 5.0), r)
		assert_lte(q.distance_to(Vector2(5.0, 5.0)), s.def.aim_miss + 0.001)


func test_save_migration_adds_no_storm() -> void:
	var r := SaveMigrations.upgrade("world", {"format": 5, "seed": 5, "weather": {}})
	assert_eq(r["data"]["storm"], {})
	assert_eq(int(r["data"]["format"]), SaveMigrations.current("world"))


func test_clouds_deterministic_in_the_footprint_towers_at_front() -> void:
	var s := _storm_here(Vector2.ZERO, 0.0)
	var a := StormClouds.specs(s)
	var b := StormClouds.specs(s)
	assert_eq(a.size(), b.size())
	assert_gt(a.size(), 40, "a lot of clouds (%d)" % a.size())
	var front_towers := 0
	var back_towers := 0
	var shelves := 0
	for i in a.size():
		assert_eq(a[i].center, b[i].center)
		assert_eq(a[i].def, b[i].def)
		var c := a[i].center
		assert_lte(absf(c.x), s.length * 0.5 + s.def.cell, "within the footprint along")
		assert_lte(absf(c.z), s.width * 0.5 + s.def.cell, "within the footprint across")
		if a[i].def.id == s.def.shelf:
			shelves += 1
		elif a[i].def.id == s.def.tower:
			if c.x > 0.0:
				front_towers += 1
			else:
				back_towers += 1
	gut.p("%d clouds: %d shelves, towers %d front, %d back" % [a.size(), shelves, front_towers, back_towers])
	assert_gt(shelves, 30, "a thick low ceiling")
	assert_gt(front_towers, back_towers, "the towers are mostly at the front (the wall)")
	var other := StormState.new()
	other.begin_at(_def(), Vector2.ZERO, 0.0, _rng(99), 30.0)
	var c2 := StormClouds.specs(other)
	assert_true(c2.size() != a.size() or c2[0].center != a[0].center, "another seed, other clouds")


## Owner request 2026-12-30: the base at least 4 times thicker (it was 180 m
## on average), dark, and closed round the columns' feet; the columns stay.
func test_base_is_thick_and_closes_round_the_columns() -> void:
	var s := _storm_here(Vector2.ZERO, 0.0)
	var specs := StormClouds.specs(s)
	var total := 0.0
	var shelves := {}  # cell -> CloudSpec
	for c in specs:
		CloudShape.fill(c)
		if c.def.id == s.def.shelf:
			total += c.top() - c.center.y
			shelves[c.cell] = c
	assert_gt(total / shelves.size(), 4.0 * 180.0, "four times as thick (%.0f m)" % (total / shelves.size()))
	for c in specs:
		if c.def.id != s.def.tower:
			continue
		var low: CloudSpec = shelves[c.cell]
		assert_almost_eq(Vector2(low.center.x - c.center.x, low.center.z - c.center.z).length(), 0.0, 0.01, "round its column")
		assert_gt(low.width, c.width, "wider than the column")
		assert_gt(c.top(), low.top() + 500.0, "the column rises well out of the base")


func test_moved_spec_keeps_its_blobs_in_place() -> void:
	var s := _storm_here(Vector2.ZERO, 0.0)
	var spec := StormClouds.specs(s)[0]
	CloudShape.fill(spec)
	var t := 300.0
	var drift := Vector3(40.0, 0.0, -25.0)
	var m := spec.moved(s.to_world(spec.center, t) - drift, spec.yaw - s.angle)
	# A blob through the storm transform lands where the copy puts it.
	var local := spec.to_drift(spec.blob_centers[0])  # storm space
	var world := s.to_world(local, t)
	assert_almost_eq((m.to_drift(spec.blob_centers[0]) + drift).distance_to(world), 0.0, 0.05)
	assert_almost_eq(m.top() - m.center.y, spec.top() - spec.center.y, 0.01)


func test_wind_is_deterministic_bounded_and_pushes_along() -> void:
	var s := _storm_here(Vector2.ZERO, 0.0)
	var t := 300.0
	var c := s.centre_at(t)
	var limit := StormWind.max_speed(s.def)
	var along := 0.0
	var spread := 0.0
	var ups := 0
	var downs := 0
	var r := _rng(4)
	var last := Vector3.ZERO
	for i in 400:
		var p := Vector3(c.x + r.randf_range(-2000.0, 2000.0), r.randf_range(50.0, 800.0), c.y + r.randf_range(-3000.0, 3000.0))
		var tt := t + r.randf_range(0.0, 200.0)
		var w := StormWind.at(s, p, tt)
		assert_eq(w, StormWind.at(s, p, tt), "the same every time")
		assert_lte(w.length(), limit + 0.001, "within max_speed")
		along += Vector2(w.x, w.z).dot(s.direction())
		spread += Vector2(w.x, w.z).dot(Vector2(-s.direction().y, s.direction().x))
		ups += 1 if w.y > 1.0 else 0
		downs += 1 if w.y < -1.0 else 0
		last = w
	along /= 400.0
	spread /= 400.0
	gut.p("mean push %.1f m/s along, %.1f across; %d up, %d down bumps" % [along, spread, ups, downs])
	assert_gt(along, s.def.push * 0.7, "pushes along the travel on average")
	assert_lt(absf(spread), s.def.gust * 0.3, "no side it always blows to")
	assert_gt(ups, 40, "bumps up")
	assert_gt(downs, 40, "and down")
	# Turbulent: it changes within a second or two at one spot.
	var p0 := Vector3(c.x, 300.0, c.y)
	var changes := 0.0
	for i in 20:
		changes += StormWind.at(s, p0, t + i * 1.5).distance_to(StormWind.at(s, p0, t + i * 1.5 + 1.5))
	assert_gt(changes / 20.0, 2.0, "gusty (%.1f m/s change in 1.5 s)" % (changes / 20.0))
	assert_eq(StormWind.at(s, Vector3(c.x + 20000.0, 300.0, c.y), t), Vector3.ZERO, "calm outside")
	assert_eq(StormWind.at(s, p0, t, 0.0), Vector3.ZERO, "ratio 0: no wind")
	assert_eq(StormWind.at(StormState.new(), p0, t), Vector3.ZERO, "no storm: no wind")


func test_move_check_allows_the_wind() -> void:
	var check := MoveCheck.new(DragonDef.new())
	var d := _def()
	var gale := StormWind.max_speed(d)
	var seconds := 1.0
	var far := check.max_speed * MoveCheck.SPEED_MARGIN * seconds + MoveCheck.SLACK + gale * 0.9
	assert_false(check.move_ok(Vector3.ZERO, Vector3(far, 0.0, 0.0), seconds), "blown that far without a storm: refused")
	check.wind_slack = gale
	assert_true(check.move_ok(Vector3.ZERO, Vector3(far, 0.0, 0.0), seconds), "in a storm: allowed")
	assert_eq(StormWind.max_speed(d, 0.0), 0.0, "ratio 0: no slack needed")
	assert_almost_eq(StormWind.max_updraft(d), d.updraft, 0.001)


func test_bolt_shape() -> void:
	var at := Vector3(100.0, 30.0, -50.0)
	var a := LightningBolt.points(42, at, 450.0)
	var b := LightningBolt.points(42, at, 450.0)
	assert_eq(a.size(), b.size())
	assert_eq(a[0], b[0], "the same seed, the same bolt on every machine")
	assert_between(a.size() - 1, LightningBolt.FORKS.x, LightningBolt.FORKS.y, "a few forks")
	var main := a[0]
	assert_almost_eq(main[0].y, 450.0, 0.01, "starts at the cloud base")
	assert_eq(main[main.size() - 1], at, "ends at the strike point")
	for i in main.size() - 1:
		assert_lt(main[i + 1].y, main[i].y + 30.0, "comes down (a jag may rise a little)")
	for f in range(1, a.size()):
		assert_gt(a[f][0].y, at.y, "forks start up in the air")
	assert_ne(LightningBolt.points(43, at, 450.0)[0], a[0], "another seed, another bolt")


func test_storm_wind_howls_but_not_in_a_cave() -> void:
	assert_eq(AmbienceRules.howl(0.0, 0.0, 0.0), 0.0, "no storm, no howl")
	assert_gt(AmbienceRules.howl(StormWind.max_speed(StormDef.new()) * AmbienceRules.WIND_GROUND, 1.0, 0.0), 0.5, "a storm's gust howls even on the ground")
	assert_eq(AmbienceRules.howl(30.0, 1.0, 1.0), 0.0, "not in a cave")

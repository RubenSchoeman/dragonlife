extends GutTest
## RaidRules: which castle raids a nest, when, and with how many. See
## docs/design/raids.md.


func _site(id: StringName, x: float, style: StringName = &"fort") -> CastleSite:
	var s := CastleSite.new()
	s.def = CastleDef.by_id(style)
	s.id = id
	s.footprint = s.def.footprint
	s.centre = Vector3(x, 20.0, 0.0)
	return s


func test_styles_have_raid_numbers() -> void:
	for id: StringName in [&"fort", &"castle"]:
		var def := CastleDef.by_id(id)
		assert_eq(def.raid_range, 1500.0)
		assert_eq(def.raid_days_min, 2.0)
		assert_eq(def.raid_days_max, 4.0)
		assert_eq(def.problems(), PackedStringArray(), "%s numbers are sound" % id)
	var bad := CastleDef.by_id(&"fort").duplicate() as CastleDef
	bad.raid_days_max = 1.0
	bad.raid_range = RaidRules.SEARCH + 1.0
	assert_eq(bad.problems().size(), 2)


func test_eligible_in_range_and_held() -> void:
	var site := _site(&"0_0", 0.0)
	var g := CastleGarrison.of(site)
	var near := Vector3(1400.0, 30.0, 300.0)  # 1432 m flat
	assert_true(RaidRules.eligible(site, g, near, 1.0))
	assert_false(RaidRules.eligible(site, g, Vector3(1600.0, 0.0, 0.0), 1.0), "out of range")
	assert_false(RaidRules.eligible(site, g, near, 0.0), "raids off")
	assert_false(RaidRules.eligible(site, null, near, 1.0))
	for role: StringName in g.full:
		if role != CastleGarrison.HORSE and role != CastleGarrison.CATAPULT:
			g.left[role] = 0
	assert_false(RaidRules.eligible(site, g, near, 1.0), "no human left, horses or not")
	g.fill()
	g.empty()
	assert_true(g.cleared)
	assert_false(RaidRules.eligible(site, g, near, 1.0), "cleared")


func test_raider_is_the_nearest_held_castle() -> void:
	var a := _site(&"a", 0.0)
	var b := _site(&"b", 1000.0, &"castle")
	var c := _site(&"c", 5000.0)
	var sites: Array[CastleSite] = [a, b, c]
	var nest := Vector3(700.0, 0.0, 0.0)
	assert_eq(RaidRules.raider(nest, sites, {}, 1.0), b, "b is 300 m away, a 700 m")
	var gb := CastleGarrison.of(b)
	gb.empty()
	assert_eq(RaidRules.raider(nest, sites, {&"b": gb}, 1.0), a, "b cleared: a takes over")
	var ga := CastleGarrison.of(a)
	ga.empty()
	assert_null(RaidRules.raider(nest, sites, {&"a": ga, &"b": gb}, 1.0), "c is too far")
	assert_null(RaidRules.raider(nest, sites, {}, 0.0), "raids off")
	assert_null(RaidRules.raider(nest, [] as Array[CastleSite], {}, 1.0))


func test_gap_is_seeded_and_in_range() -> void:
	var def := CastleDef.by_id(&"fort")
	var seen := {}
	for count in 40:
		var d := RaidRules.gap_days(7, &"1_2", 3, count, def)
		assert_between(d, 2.0, 4.0)
		assert_eq(d, RaidRules.gap_days(7, &"1_2", 3, count, def), "same inputs, same gap")
		seen[snappedf(d, 0.01)] = true
	assert_gt(seen.size(), 30, "the gaps vary from raid to raid")
	var g := RaidRules.gap_days(7, &"1_2", 3, 0, def)
	assert_ne(g, RaidRules.gap_days(8, &"1_2", 3, 0, def), "another world")
	assert_ne(g, RaidRules.gap_days(7, &"1_3", 3, 0, def), "another castle")
	assert_ne(g, RaidRules.gap_days(7, &"1_2", 4, 0, def), "another nest")
	assert_almost_eq(RaidRules.next_time(1000.0, 7, &"1_2", 3, 0, def, 1200.0), 1000.0 + g * 1200.0, 0.001)


func test_wanted_grows_with_level_and_ratio() -> void:
	var def := CastleDef.by_id(&"fort")
	assert_eq(RaidRules.wanted(1, 1.0, def), 3)
	assert_eq(RaidRules.wanted(10, 1.0, def), 6)
	assert_eq(RaidRules.wanted(20, 1.0, def), 8)
	assert_eq(RaidRules.wanted(30, 1.0, def), 11)
	assert_eq(RaidRules.wanted(10, 1.5, def), 8, "hard")
	assert_eq(RaidRules.wanted(1, 0.5, def), 2, "easy")
	assert_eq(RaidRules.wanted(1, 0.01, def), 1, "at least one")
	assert_eq(RaidRules.wanted(30, 0.0, def), 0, "raids off")


func test_group_size_capped_by_what_the_castle_spares() -> void:
	var fort := _site(&"f", 0.0)
	var g := CastleGarrison.of(fort)
	assert_eq(g.humans_left(), 12)
	assert_eq(RaidRules.spare(g, fort.def), 9, "a quarter stays home")
	assert_eq(RaidRules.group_size(1, 1.0, g, fort.def), 3)
	assert_eq(RaidRules.group_size(30, 1.0, g, fort.def), 9)
	var castle := _site(&"c", 0.0, &"castle")
	var gc := CastleGarrison.of(castle)
	assert_eq(RaidRules.group_size(30, 1.0, gc, castle.def), 11)
	assert_eq(RaidRules.group_size(30, 2.0, gc, castle.def), 17, "22 left, 5 stay")
	# Down to four archers: one stays home; fewer, they all go.
	for role: StringName in g.full:
		g.left[role] = 0
	g.left[&"archer"] = 4
	assert_eq(RaidRules.group_size(30, 1.0, g, fort.def), 3)
	g.left[&"archer"] = 2
	assert_eq(RaidRules.group_size(30, 1.0, g, fort.def), 2)
	g.left[&"archer"] = 1
	assert_eq(RaidRules.group_size(30, 1.0, g, fort.def), 1, "the last one still goes")
	g.left[&"archer"] = 0
	assert_eq(RaidRules.group_size(30, 1.0, g, fort.def), 0)
	g.fill()
	g.empty()
	assert_eq(RaidRules.group_size(30, 1.0, g, fort.def), 0, "cleared")
	assert_eq(RaidRules.group_size(30, 1.0, null, fort.def), 0)


func test_level_of_takes_the_highest() -> void:
	assert_eq(RaidRules.level_of([] as Array[int]), 1)
	assert_eq(RaidRules.level_of([4] as Array[int]), 4)
	assert_eq(RaidRules.level_of([4, 9] as Array[int]), 9)


func test_warning_an_hour_before() -> void:
	var def := CastleDef.by_id(&"fort")
	assert_eq(def.raid_warning, 1.0)
	assert_almost_eq(RaidRules.warning_seconds(def, 1200.0), 50.0, 0.001)
	var bad := def.duplicate() as CastleDef
	bad.raid_warning = 48.0
	assert_eq(bad.problems().size(), 1, "warned before the last raid")


func test_compass() -> void:
	var o := Vector3.ZERO
	assert_eq(RaidRules.compass(o, Vector3(0, 0, -100)), "north")
	assert_eq(RaidRules.compass(o, Vector3(100, 5, -100)), "north-east")
	assert_eq(RaidRules.compass(o, Vector3(100, 0, 0)), "east")
	assert_eq(RaidRules.compass(o, Vector3(0, 0, 100)), "south")
	assert_eq(RaidRules.compass(o, Vector3(-100, 0, 10)), "west")
	assert_eq(RaidRules.compass(o, Vector3(-100, 0, -90)), "north-west")
	assert_eq(RaidRules.compass(o, o), "")

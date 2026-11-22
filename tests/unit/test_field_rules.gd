extends GutTest
## Phase 26: the field cycle (FieldRules, PlotState, FarmWork): stage by
## stage, no growth without water, spoiling, harvest, a dragon's meal, the
## seeded mix and the off-screen work-out. See docs/design/farms.md,
## "Phase 26".


func _wheat(stage: int, at: float) -> PlotState:
	var s := PlotState.new()
	s.crop = &"wheat"
	s.stage = stage
	s.at = at
	return s


func _pick(crop: StringName) -> Callable:
	return func(_cycle: int) -> StringName: return crop


func _farm(style: StringName = &"farm") -> FarmSite:
	var f := FarmSite.new()
	f.def = FarmDef.by_id(style)
	f.id = &"t/0"
	f.layout_seed = 4242
	return f


func test_crops_load_and_check() -> void:
	for id in [&"wheat", &"barley", &"cabbage", &"carrot", &"turnip"]:
		var c := CropDef.by_id(id)
		assert_not_null(c, "crop %s" % id)
		if c == null:
			continue
		assert_eq(c.problems().size(), 0, "%s: %s" % [id, c.problems()])
		assert_true(FoodDef.exists(c.food), "%s food" % id)
		assert_gt(c.total_hours(), 30.0)
	assert_eq(ContentRegistry.problems().size(), 0, str(ContentRegistry.problems()))


func test_the_cycle_job_by_job() -> void:
	var s := PlotState.new()
	s.stage = FieldRules.STUBBLE
	assert_eq(FieldRules.job_of(s), FieldRules.PLOUGH)
	FieldRules.work(s, FieldRules.PLOUGH, 10.0, _pick(&"wheat"))
	assert_eq(s.stage, FieldRules.PLOUGHED)
	assert_eq(FieldRules.job_of(s), FieldRules.SOW)
	assert_eq(FieldRules.work(s, FieldRules.WATER, 10.0, _pick(&"wheat")), [], "a job the plot does not want does nothing")
	FieldRules.work(s, FieldRules.SOW, 11.0, _pick(&"wheat"))
	assert_eq(s.stage, FieldRules.SOWN)
	assert_eq(s.crop, &"wheat")
	assert_eq(s.cycle, 1)
	# Sown wheat waits for water.
	assert_eq(FieldRules.job_of(s), FieldRules.WATER)
	assert_false(FieldRules.grow(s, 100.0), "no growth before watering")
	FieldRules.work(s, FieldRules.WATER, 12.0, _pick(&"wheat"))
	assert_eq(FieldRules.job_of(s), FieldRules.NONE)
	FieldRules.grow(s, 12.0 + 8.0)
	assert_eq(s.stage, FieldRules.SPROUTING, "8 h after watering it sprouts")
	FieldRules.grow(s, 20.0 + 16.0)
	assert_eq(s.stage, FieldRules.GROWING, "sprouting needs no water for wheat")
	assert_eq(FieldRules.job_of(s), FieldRules.WATER)
	FieldRules.work(s, FieldRules.WATER, 40.0, _pick(&"wheat"))
	FieldRules.grow(s, 63.9)
	assert_eq(s.stage, FieldRules.GROWING)
	FieldRules.grow(s, 64.0)
	assert_eq(s.stage, FieldRules.RIPE)
	assert_eq(FieldRules.job_of(s), FieldRules.HARVEST)
	var got := FieldRules.work(s, FieldRules.HARVEST, 65.0, _pick(&"wheat"))
	assert_eq(got, [&"wheat", 4])
	assert_eq(s.stage, FieldRules.STUBBLE)
	assert_eq(s.crop, &"wheat", "stubble keeps its crop's look until ploughed")


func test_ripe_spoils_to_stubble() -> void:
	var s := _wheat(FieldRules.RIPE, 100.0)
	FieldRules.grow(s, 147.0)
	assert_eq(s.stage, FieldRules.RIPE)
	FieldRules.grow(s, 148.5)
	assert_eq(s.stage, FieldRules.STUBBLE)
	assert_almost_eq(s.at, 148.0, 0.001, "spoilt at its spoil time, not when looked at")


func test_a_dragon_eats_a_plot() -> void:
	var s := _wheat(FieldRules.GROWING, 0.0)
	assert_almost_eq(FieldRules.portions(s), 4.0, 0.001, "growing: half")
	s.stage = FieldRules.RIPE
	assert_almost_eq(FieldRules.portions(s), 8.0, 0.001)
	assert_almost_eq(FieldRules.eat(s, 3.0, 5.0), 3.0, 0.001)
	assert_eq(s.stage, FieldRules.RIPE)
	var got := FieldRules.work(s.copy(), FieldRules.HARVEST, 5.0, _pick(&"wheat"))
	assert_eq(got, [&"wheat", 2], "a part-eaten plot yields less")
	assert_almost_eq(FieldRules.eat(s, 10.0, 6.0), 5.0, 0.001, "no more than is left")
	assert_eq(s.stage, FieldRules.STUBBLE, "all eaten: stubble")
	assert_eq(FieldRules.portions(s), 0.0)
	var sown := _wheat(FieldRules.SOWN, 0.0)
	assert_eq(FieldRules.eat(sown, 1.0, 1.0), 0.0, "nothing to eat before it grows")


func test_work_hours() -> void:
	assert_eq(FieldRules.work_hour(10.0), 10.0)
	assert_eq(FieldRules.work_hour(3.0), 6.0)
	assert_eq(FieldRules.work_hour(21.0), 30.0)
	assert_eq(FieldRules.work_hour(24.0 * 5 + 22.0), 24.0 * 6 + 6.0)
	assert_eq(FieldRules.slowness(10, 0), 0.0)
	assert_eq(FieldRules.slowness(10, 3), 1.0)
	assert_almost_eq(FieldRules.slowness(18, 2), 2.25, 0.001)


func test_off_screen_farmers_keep_the_fields_going() -> void:
	var s := PlotState.new()
	s.stage = FieldRules.STUBBLE
	s.at = 8.0
	var got := FieldRules.advance(s, 8.0 + 24.0 * 10.0, _pick(&"wheat"), 1.0)
	assert_gte(got.size(), 3, "ten days: several harvests (%d)" % got.size())
	for g: Array in got:
		assert_eq(g, [&"wheat", 4])
	# Without farmers: a ripe plot spoils and the stubble stays.
	var idle := _wheat(FieldRules.RIPE, 8.0)
	assert_eq(FieldRules.advance(idle, 300.0, _pick(&"wheat"), 0.0), [])
	assert_eq(idle.stage, FieldRules.STUBBLE)
	var sown := _wheat(FieldRules.SOWN, 8.0)
	FieldRules.advance(sown, 300.0, _pick(&"wheat"), 0.0)
	assert_eq(sown.stage, FieldRules.SOWN, "nobody waters it: it waits")


func test_night_work_waits_for_morning() -> void:
	var s := PlotState.new()
	s.stage = FieldRules.STUBBLE
	s.at = 21.0  # 21:00 on day 0
	FieldRules.advance(s, 24.0 + 5.0, _pick(&"wheat"), 1.0)
	assert_eq(s.stage, FieldRules.STUBBLE, "not ploughed in the night")
	FieldRules.advance(s, 24.0 + 8.0, _pick(&"wheat"), 1.0)
	assert_eq(s.stage, FieldRules.PLOUGHED)
	assert_almost_eq(s.at, 24.0 + 6.0 + 1.5, 0.001, "ploughed from 6:00")


func test_one_go_or_many_steps_agree() -> void:
	for seed in 12:
		var pick := _pick([&"wheat", &"cabbage", &"turnip"][seed % 3])
		var a := FieldRules.seeded(seed, pick)
		var b := a.copy()
		var got_a := FieldRules.advance(a, 400.0, pick, 1.5)
		var got_b: Array = []
		var t := 8.0
		while t < 400.0:
			t = minf(t + 0.37 + float(seed) * 0.11, 400.0)
			got_b.append_array(FieldRules.advance(b, t, pick, 1.5))
		assert_true(a.equals(b), "seed %d: %s vs %s" % [seed, a.to_save(), b.to_save()])
		assert_eq(got_a.size(), got_b.size(), "seed %d: harvests" % seed)


func test_a_long_gap_is_bounded() -> void:
	var s := PlotState.new()
	s.stage = FieldRules.STUBBLE
	s.at = 0.0
	var t0 := Time.get_ticks_usec()
	FieldRules.advance(s, 24.0 * 365.0, _pick(&"wheat"), 1.0)
	assert_lt(Time.get_ticks_usec() - t0, 50000, "a year's gap is cheap")
	assert_gte(s.at, 24.0 * 365.0 - FieldRules.MAX_GAP - 100.0)


func test_seeded_farm_is_mixed_and_repeatable() -> void:
	var f := _farm(&"grain")
	var w := FarmWork.of(f, 18)
	var again := FarmWork.of(f, 18)
	assert_eq(w.plots.size(), 18)
	assert_eq(w.farmers_left, 4)
	var stages := {}
	for i in 18:
		stages[w.plots[i].stage] = true
		assert_true(w.plots[i].equals(again.plots[i]), "plot %d the same from the seed" % i)
		if w.plots[i].stage >= FieldRules.SOWN:
			assert_true(w.plots[i].crop in [&"wheat", &"barley"], "grain grows %s" % w.plots[i].crop)
	assert_gte(stages.size(), 4, "a mix of stages: %s" % str(stages.keys()))
	assert_false(w.differs(), "untouched: not saved")


func test_farm_work_advances_and_saves() -> void:
	var w := FarmWork.of(_farm(), 10)
	var start := w.look_key()
	assert_true(w.advance(8.0 + 24.0 * 3.0), "three days on, the fields moved")
	assert_ne(w.look_key(), start)
	assert_false(w.store.is_empty(), "harvests in the store: %s" % w.store.describe())
	var saved := w.to_save()
	var back := FarmWork.of(_farm(), 10)
	back.from_save(saved)
	assert_eq(back.look_key(), w.look_key())
	assert_eq(back.store.goods, w.store.goods)
	assert_true(back.differs())
	# A farmer's job and a dragon's meal.
	var i := 0
	w.set_plot(i, FieldRules.RIPE, &"cabbage", 100.0)
	assert_eq(w.plots[i].crop, &"cabbage")
	var before := int(w.store.units(&"cabbage"))
	assert_eq(w.work(i, FieldRules.HARVEST, 100.5), [&"cabbage", 6])
	assert_eq(int(w.store.units(&"cabbage")), before + 6)
	w.set_plot(1, FieldRules.RIPE, &"turnip", 100.0)
	assert_almost_eq(w.eat(1, 2.0, 100.2), 2.0, 0.001)
	w.farmer_died()
	assert_eq(w.farmers_left, 2)
	var back2 := FarmWork.of(_farm(), 10)
	back2.from_save(w.to_save())
	assert_eq(back2.farmers_left, 2)
	assert_almost_eq(back2.plots[1].eaten, 2.0, 0.001)


func test_live_farms_only_grow() -> void:
	var w := FarmWork.of(_farm(), 10)
	for s in w.plots:
		s.stage = FieldRules.STUBBLE
	w.advance(8.0 + 48.0, true)
	for s in w.plots:
		assert_eq(s.stage, FieldRules.STUBBLE, "no off-screen ploughing while the farmers are out")


func test_off_screen_work_waits_for_the_farmers_going_in() -> void:
	var s := PlotState.new()
	s.stage = FieldRules.STUBBLE
	s.at = 7.0  # waiting since 7:00 while the farmers were out
	FieldRules.advance(s, 20.5, _pick(&"wheat"), 1.0, 20.0)
	assert_eq(s.stage, FieldRules.STUBBLE, "not done behind their backs at dusk")
	FieldRules.advance(s, 24.0 + 8.0, _pick(&"wheat"), 1.0, 20.0)
	assert_eq(s.stage, FieldRules.PLOUGHED, "done the next morning")
	assert_almost_eq(s.at, 24.0 + 6.0 + 1.5, 0.001)

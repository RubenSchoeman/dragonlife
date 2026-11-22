extends GutTest
## Phase 29 task 3: castles pay their farms. Loads bought at the castle's
## sell price while its purse lasts (the rest taken unpaid), Rent at
## RENT_HOUR (off-screen days, a farm without farmers pays nothing), coin
## conserved, saved "rent_at" and "coin". See docs/design/economy.md,
## "Phase 29".


func _castle_site(style: StringName = &"fort", id: StringName = &"a") -> CastleSite:
	var c := CastleSite.new()
	c.def = CastleDef.by_id(style)
	c.id = id
	return c


func _farm_site(id: StringName, castle: StringName = &"a", style: StringName = &"farm") -> FarmSite:
	var f := FarmSite.new()
	f.def = FarmDef.by_id(style)
	f.id = id
	f.castle_id = castle
	f.layout_seed = hash(id)
	f.plots_laid = true
	return f


## A castle and its farms (no plots: only the stores move) wired as on the
## server.
func _world(farms: Array[FarmSite], castle: CastleSite = null) -> Array:
	var c := castle if castle != null else _castle_site()
	var gs := GarrisonService.new(FaunaSim.new(CreatureTerrain.new()))
	gs.extra.append(c)
	var fw := FarmWorkService.new(null, null)
	fw.extra.append_array(farms)
	fw.castle_store = gs.buy_load
	fw.castle_coin = gs.rent_in
	return [gs, fw, c]


func test_rent_hours() -> void:
	assert_eq(Rent.hours_between(10.0, 40.0), [18.0] as Array[float])
	assert_eq(Rent.hours_between(18.0, 66.0), [42.0, 66.0] as Array[float], "after, up to and with")
	assert_eq(Rent.hours_between(20.0, 20.0), [] as Array[float])
	assert_eq(Rent.hours_between(-INF, 1000.0).size(), 10, "at most MAX_BACK hours back")
	assert_eq(Rent.due(25, 100, 3), 25)
	assert_eq(Rent.due(25, 10, 3), 10, "all it has when less")
	assert_eq(Rent.due(25, 100, 0), 0, "no farmer left: nothing")
	assert_eq(Rent.pay_for(10, 3, 100), [30, 10])
	assert_eq(Rent.pay_for(10, 3, 20), [18, 6], "while the purse lasts")
	assert_eq(Rent.pay_for(10, 0, 100), [0, 0], "not wanted: not paid")
	assert_eq(FarmDef.by_id(&"farm").rent, 10)
	assert_eq(FarmDef.by_id(&"grain").rent, 12)
	assert_eq(FarmDef.by_id(&"dairy").rent, 9)


func test_a_load_is_paid_at_the_castles_sell_price() -> void:
	var f := _farm_site(&"a/0")
	var parts := _world([f] as Array[FarmSite])
	var gs: GarrisonService = parts[0]
	var fw: FarmWorkService = parts[1]
	var st := gs.store_of(&"a")
	var list := StoreWants.price_list(st, StoreWants.of_castle(), gs.food_want(&"a"))
	var price := int(list[&"wheat"]["sell"])
	assert_gt(price, 0)
	var w := fw.work_of(f)
	var before := st.units(&"wheat")
	var paid := w.deliver_load([[&"wheat", 3], [&"eggs", 5]], 10.0)
	var expect := 3 * price + 5 * int(list[&"eggs"]["sell"])
	assert_eq(paid, expect, "priced before the load went in")
	assert_eq(w.store.coin, 60 + expect)
	assert_eq(st.coin, 400 - expect)
	assert_eq(st.units(&"wheat"), before + 3.0)
	assert_eq(w.earned_today, expect)
	assert_eq(w.unpaid, 0)
	assert_true(w.differs(), "a paid farm is saved")


func test_a_poor_castle_pays_part_and_takes_the_rest() -> void:
	var f := _farm_site(&"a/0")
	var parts := _world([f] as Array[FarmSite])
	var gs: GarrisonService = parts[0]
	var fw: FarmWorkService = parts[1]
	var st := gs.store_of(&"a")
	st.coin = 5
	var price := int(StoreWants.price_list(st, StoreWants.of_castle(), gs.food_want(&"a"))[&"eggs"]["sell"])
	var w := fw.work_of(f)
	var before := st.units(&"eggs")
	var paid := w.deliver_load([[&"eggs", 10]], 10.0)
	assert_eq(paid, (5 / price) * price)
	assert_eq(w.unpaid, 10 - 5 / price, "the rest went in unpaid")
	assert_eq(st.units(&"eggs"), before + 10.0, "every unit went in")
	assert_eq(st.coin, 5 - paid)


func test_rent_at_the_hour_and_off_screen() -> void:
	var f := _farm_site(&"a/0")
	var parts := _world([f] as Array[FarmSite])
	var gs: GarrisonService = parts[0]
	var fw: FarmWorkService = parts[1]
	var w := fw.work_of(f)
	w.rent = 10
	var castle := gs.store_of(&"a")
	w.advance(12.0)
	assert_eq(w.rent_at, 12.0, "the first look only sets the hour")
	assert_eq(w.store.coin, 60)
	w.advance(17.9)
	assert_eq(w.store.coin, 60, "not yet")
	w.advance(18.0)
	assert_eq(w.store.coin, 60 - w.rent, "paid at 18:00")
	assert_eq(castle.coin, 400 + w.rent)
	assert_eq(w.rent_today, w.rent)
	# Three days off-screen: three rents (no loads: no plots, an empty barn).
	w.advance(18.0 + 72.0)
	assert_eq(w.store.coin, 60 - 4 * w.rent)
	# Poorer than its rent: all it has.
	w.store.coin = 3
	w.advance(18.0 + 96.0)
	assert_eq(w.store.coin, 0)
	assert_eq(castle.coin, 400 + 4 * w.rent + 3, "coin conserved")
	w.advance(18.0 + 120.0)
	assert_eq(castle.coin, 400 + 4 * w.rent + 3, "an empty purse pays nothing")


func test_a_farm_without_farmers_pays_nothing() -> void:
	var f := _farm_site(&"a/0")
	var parts := _world([f] as Array[FarmSite])
	var gs: GarrisonService = parts[0]
	var w := (parts[1] as FarmWorkService).work_of(f)
	w.farmers_left = 0
	w.advance(0.0)
	w.advance(100.0)
	assert_eq(w.store.coin, 60)
	assert_eq(gs.store_of(&"a").coin, 400)
	assert_eq(w.rent_at, 100.0, "the clock moves on")


func test_a_cleared_castle_takes_rent() -> void:
	var f := _farm_site(&"a/0")
	var parts := _world([f] as Array[FarmSite])
	var gs: GarrisonService = parts[0]
	var c: CastleSite = parts[2]
	gs.garrison_of(c).empty()
	var w := (parts[1] as FarmWorkService).work_of(f)
	w.advance(0.0)
	w.advance(24.0)
	assert_eq(gs.store_of(&"a").coin, 400 + w.rent)


func test_loads_before_rent_on_the_same_day() -> void:
	var f := _farm_site(&"a/0")
	var parts := _world([f] as Array[FarmSite])
	var gs: GarrisonService = parts[0]
	var w := (parts[1] as FarmWorkService).work_of(f)
	w.advance(0.0)
	w.store.coin = 0
	w.store_add(&"eggs", 30.0)
	w.advance(20.0)
	assert_gt(w.earned_today, 0, "the loads at 10:00 and 15:00 were paid")
	assert_eq(w.rent_today, w.rent, "and rent was paid from it at 18:00")
	assert_eq(w.store.coin + gs.store_of(&"a").coin, 400, "coin conserved")


func test_coin_conserved_over_ten_days_with_two_farms() -> void:
	var farms: Array[FarmSite] = [_farm_site(&"a/0"), _farm_site(&"a/1", &"a", &"grain")]
	var parts := _world(farms)
	var gs: GarrisonService = parts[0]
	var fw: FarmWorkService = parts[1]
	var c: CastleSite = parts[2]
	var total := gs.store_of(&"a").coin
	for f in farms:
		total += fw.work_of(f).store.coin
	fw.advance_farms_of(c, 0.0)
	gs.eat(&"a", 0.0)
	for hour in range(1, 240):
		if hour % 24 == 6:
			fw.work_of(farms[0]).store_add(&"cabbage", 8.0)
			fw.work_of(farms[1]).store_add(&"wheat", 6.0)
		gs.eat(&"a", float(hour))  # brings the farms to the clock first
	var now := gs.store_of(&"a").coin
	for f in farms:
		var w := fw.work_of(f)
		assert_gt(w.store.coin, -1)
		now += w.store.coin
	assert_eq(now, total, "no coin made or lost")


func test_rent_at_and_coin_are_saved() -> void:
	var f := _farm_site(&"a/0")
	var parts := _world([f] as Array[FarmSite])
	var fw: FarmWorkService = parts[1]
	var w := fw.work_of(f)
	w.advance(0.0)
	w.advance(30.0)
	var out := {}
	fw.add_to_save(out)
	var rec: Dictionary = out["a/0"]
	assert_eq(float(rec["rent_at"]), 30.0)
	assert_eq(int(rec["coin"]), 60 - w.rent, "the farm's purse goes through the service's record")
	var parts2 := _world([f] as Array[FarmSite])
	var fw2: FarmWorkService = parts2[1]
	fw2.from_save(out)
	var w2 := fw2.work_of(f)
	assert_eq(w2.rent_at, 30.0)
	assert_eq(w2.store.coin, 60 - w.rent)
	w2.advance(40.0)
	assert_eq(w2.store.coin, 60 - w.rent, "no second rent for the same day")


## Balance (design aim): a farm working its fields off-screen earns about
## its rent from its loads at a fed fort, and more at a hungry one.
func test_a_working_farm_earns_about_its_rent() -> void:
	for fed: bool in [false, true]:
		for style: StringName in [&"farm", &"grain", &"dairy"]:
			var site := _farm_site(&"a/0", &"a", style)
			var gs := GarrisonService.new(FaunaSim.new(CreatureTerrain.new()))
			var c := _castle_site()
			gs.extra.append(c)
			gs.garrison_of(c)
			gs.eat(&"a", 0.0)
			var w := FarmWork.of(site, site.def.plots)
			w.ship = func(load: Array) -> Variant: return gs.buy_load(&"a", load)
			w.pay_rent = func(n: int) -> void: gs.rent_in(&"a", n)
			w.advance(0.0)
			var earned := 0
			for d in range(1, 21):
				w.advance(d * 24.0)
				gs.eat(&"a", d * 24.0)
				var st := gs.store_of(&"a")
				if fed:
					st.add(&"turnip", maxf(gs.food_want(&"a") - st.food_value(), 0.0) / 12.0)
				else:
					# Hungry: its other farms burnt, the soldiers eat all one farm brings.
					for g: StringName in st.goods.keys():
						st.take(g, st.units(g))
				if d > 10:
					earned += w.earned_today
			var per_day := earned / 10.0
			if fed:
				assert_between(per_day, w.rent * 0.75, w.rent * 1.5, "%s at a fed fort: about its rent" % style)
			else:
				assert_gt(per_day, w.rent * 1.5, "%s at a hungry fort: well over its rent" % style)
			gut.p("%s: earns %.1f a day for loads, rent %d, castle fed %.2f" % [style, per_day, w.rent, gs.food_of(&"a").fed])

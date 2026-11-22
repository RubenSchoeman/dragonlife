extends GutTest
## Phase 29 task 2: castle food. CastleFood (need from the roles, eating
## the most-held good first, fed easing, the regrowth ratio, start stock)
## and GarrisonService eating once an in-game hour, its farms brought to the
## clock first, at most MAX_BACK days back, saved keys. See
## docs/design/economy.md, "Phase 29".


func _castle_site(style: StringName = &"fort", id: StringName = &"a") -> CastleSite:
	var c := CastleSite.new()
	c.def = CastleDef.by_id(style)
	c.id = id
	return c


func _service(c: CastleSite) -> GarrisonService:
	var gs := GarrisonService.new(FaunaSim.new(CreatureTerrain.new()))
	gs.extra.append(c)
	return gs


func test_need_from_the_roles() -> void:
	assert_eq(HumanDef.by_id(&"footman").eats, 6.0)
	assert_eq(HumanDef.by_id(&"knight").eats, 7.0)
	assert_eq(HumanDef.by_id(&"horse_archer").eats, 7.0)
	assert_eq(HumanDef.by_id(&"farmer").eats, 0.0, "farmers eat at home")
	assert_eq(CastleFood.need_of({&"footman": 2, &"knight": 1, &"horse": 5, &"catapult": 2}), 19.0, "horses graze, engines eat nothing")
	var g := CastleGarrison.of(_castle_site())
	# A fort: 3 archers, 6 footmen, 1 knight, 2 riders.
	assert_eq(CastleFood.full_need(g), 73.0)
	assert_eq(CastleFood.need_per_day(g), 73.0)
	g.died(&"footman")
	assert_eq(CastleFood.need_per_day(g), 67.0, "the dead eat nothing")
	assert_eq(CastleFood.full_need(g), 73.0)
	g.empty()
	assert_eq(CastleFood.need_per_day(g), 0.0, "a ruin eats nothing")


func test_eats_the_most_held_good_first() -> void:
	var st := FarmStore.new(300)
	st.add(&"turnip", 10.0)  # 12 food a unit
	st.add(&"eggs", 2.0)  # 16 food a unit
	var share := CastleFood.eat(st, 1.0, 24.0)
	assert_eq(share, 1.0, "all it needed")
	assert_almost_eq(st.units(&"turnip"), 8.0, 0.001, "the turnips (most units) went first")
	assert_eq(st.units(&"eggs"), 2.0)
	# Down to fractions: half a turnip's food.
	CastleFood.eat(st, 1.0, 6.0)
	assert_almost_eq(st.units(&"turnip"), 7.5, 0.001)
	# More than it holds: everything goes, the share is what was there.
	var held := st.food_value()
	share = CastleFood.eat(st, 1.0, held * 2.0)
	assert_almost_eq(share, 0.5, 0.001)
	assert_true(st.edible().is_empty(), "eaten empty")
	st.add(&"wool", 5.0)
	assert_eq(CastleFood.eat(st, 1.0, 10.0), 0.0, "wool is not food")
	assert_eq(st.units(&"wool"), 5.0)
	assert_eq(CastleFood.eat(st, 1.0, 0.0), 1.0, "nothing needed: all of it eaten")


func test_fed_eases_and_slows_regrowth() -> void:
	var f := CastleFood.new()
	assert_eq(f.fed, 1.0)
	assert_eq(f.regrow_ratio(), 1.0)
	f.ease(0.0, 0.5)
	assert_almost_eq(f.fed, 0.5, 0.0001, "half a day of nothing: half fed")
	f.ease(0.0, 1.0)
	assert_eq(f.fed, 0.0, "a whole day of nothing: starving")
	assert_eq(f.regrow_ratio(), CastleFood.HUNGRY_RATIO, "a quarter pace")
	for i in 24:
		f.ease(1.0, 1.0 / 24.0)
	assert_gt(f.fed, 0.6, "a day of full meals hour by hour")
	assert_lt(f.fed, 1.0)
	f.fed = 0.5
	assert_almost_eq(f.regrow_ratio(), 0.625, 0.0001)


func test_start_stock_from_the_farms_crops() -> void:
	var w := CastleFood.stock_weights([FarmDef.by_id(&"farm")])
	assert_eq(float(w[&"wheat"]), 2.0)
	assert_eq(float(w[&"turnip"]), 1.0)
	assert_eq(CastleFood.stock_weights([]), CastleFood.PLAIN_STOCK, "no farms: wheat and barley")
	var stock := CastleFood.start_stock(100.0, 3.0, {&"wheat": 1.0, &"wool": 5.0})
	assert_eq(stock.keys(), [&"wheat"], "only food")
	assert_almost_eq(float(stock[&"wheat"]), 25.0, 0.01, "300 food in wheat (12 a unit)")
	# A fort's store starts with 3 days of its need (73 a day).
	var c := _castle_site()
	var gs := _service(c)
	var st := gs.store_of(c.id)
	assert_almost_eq(st.food_value(), 219.0, 1.0)
	assert_false(st.touched)
	assert_true(gs.to_save().is_empty(), "the start stock is not saved")
	# With farm styles: their crops.
	var gs2 := _service(c)
	gs2.farm_styles = func(_s: CastleSite) -> Array: return [FarmDef.by_id(&"farm")]
	var st2 := gs2.store_of(c.id)
	assert_true(st2.units(&"wheat") > st2.units(&"turnip"), "wheat weighs twice")
	assert_true(st2.units(&"cabbage") > 0.0)
	assert_eq(st2.units(&"barley"), 0.0, "a farm grows no barley")


func test_eats_once_an_hour_with_the_farms_first() -> void:
	var c := _castle_site()
	var gs := _service(c)
	var advanced := []
	gs.farms_advance = func(s: CastleSite, now: float) -> void: advanced.append([s.id, now])
	gs.garrison_of(c)
	var st := gs.store_of(c.id)
	var start := st.food_value()
	assert_eq(gs.eat(c.id, 100.0), 0, "the first look only sets the hour")
	assert_eq(gs.food_of(c.id).ate_at, 100.0)
	assert_eq(gs.eat(c.id, 100.9), 0, "not an hour yet")
	assert_eq(gs.eat(c.id, 101.5), 1)
	assert_eq(advanced, [[c.id, 101.5]], "its farms brought to the clock first")
	assert_almost_eq(st.food_value(), start - 73.0 / 24.0, 0.01, "an hour's food")
	assert_eq(gs.food_of(c.id).ate_at, 101.0, "whole hours: the half hour carries over")
	assert_eq(gs.eat(c.id, 101.5 + 24.0 * 30.0), int(GarrisonService.MAX_BACK * 24.0), "ten days back at most")
	assert_true(st.edible().is_empty(), "three days' stock eaten in ten days")
	assert_lt(gs.food_of(c.id).fed, 0.01, "starving")
	assert_true(st.touched)
	var rec := gs.to_save()
	assert_true(rec["a"].has("store"), "an eaten-empty store is saved")
	assert_true(rec["a"].has("fed"))
	assert_true(rec["a"].has("ate_at"))
	var gs2 := _service(c)
	gs2.from_save(JSON.parse_string(JSON.stringify(rec)))
	assert_true(gs2.store_of(c.id).edible().is_empty(), "still empty after a reload, not the start stock")
	assert_almost_eq(gs2.food_of(c.id).fed, gs.food_of(c.id).fed, 0.001)
	assert_almost_eq(gs2.food_of(c.id).ate_at, gs.food_of(c.id).ate_at, 0.001)


func test_cleared_and_empty_castles_do_not_eat() -> void:
	var c := _castle_site()
	var gs := _service(c)
	var g := gs.garrison_of(c)
	gs.eat(c.id, 0.0)
	g.empty()
	gs.food_of(c.id).fed = 0.4
	var before := gs.store_of(c.id).food_value()
	assert_eq(gs.eat(c.id, 48.0), 0)
	assert_eq(gs.store_of(c.id).food_value(), before, "nobody eats")
	assert_eq(gs.food_of(c.id).fed, 0.4, "fed stays")
	assert_eq(gs.food_of(c.id).ate_at, 48.0, "the clock moves on")


func test_a_hungry_castle_regrows_and_levies_slower() -> void:
	var c := _castle_site()
	var gs := _service(c)
	var g := gs.garrison_of(c)
	for i in 4:
		g.died(&"footman")
	# 8 left: 2 groups a day. Starving: a quarter of that.
	gs.food_of(c.id).fed = 0.0
	gs.regrow(1.0)
	assert_eq(g.count(&"footman"), 2, "half a footman: none yet")
	assert_almost_eq(g.regrow, 0.5, 0.001)
	gs.food_of(c.id).fed = 1.0
	gs.regrow(0.25)
	assert_eq(g.count(&"footman"), 3, "fed: full pace")
	# The levy: farms send recruits at the same ratio.
	var gl := _service(c)
	gl.farms = func(_s: CastleSite) -> Dictionary: return {&"a/0": 3}
	var empty := gl.garrison_of(c)
	empty.empty()
	empty.cleared = false
	gl.food_of(c.id).fed = 0.0
	gl.regrow(2.0)
	assert_eq(empty.humans_left(), 0, "starving: two days bring half a recruit")
	assert_almost_eq(empty.levy, 0.5, 0.001)
	gl.food_of(c.id).fed = 1.0
	gl.regrow(0.5)
	assert_eq(empty.humans_left(), 1, "fed: one a day")


func test_food_want_is_the_full_garrisons() -> void:
	var c := _castle_site()
	var gs := _service(c)
	assert_almost_eq(gs.food_want(c.id), 73.0 * CastleFood.WANT_DAYS, 0.01)
	var st := gs.store_of(c.id)
	var full := StoreWants.price_list(st, StoreWants.of_castle(), gs.food_want(c.id))
	CastleFood.eat(st, 3.0, 73.0)
	var hungry := StoreWants.price_list(st, StoreWants.of_castle(), gs.food_want(c.id))
	assert_gt(hungry[&"wheat"]["price"], full[&"wheat"]["price"], "short of food: wheat dearer")
	assert_eq(hungry[&"wheat"]["price"], 2.0 * GoodDef.by_id(&"wheat").base_price, "none left: twice")


func test_content_numbers() -> void:
	for def: HumanDef in ContentRegistry.all("humans"):
		assert_true(def.eats >= 0.0, "%s eats" % def.id)
	for def: CastleDef in ContentRegistry.all("castles"):
		assert_eq(def.start_food_days, 3.0)
		var need := CastleFood.need_of(def.garrison)
		var stock := CastleFood.start_stock(need, def.start_food_days, CastleFood.PLAIN_STOCK)
		var units := 0.0
		for g: StringName in stock:
			units += float(stock[g])
		assert_lt(units, float(def.store_capacity), "%s's start stock fits its store" % def.id)


## Task 4: the castle record carries the store, purse, fed and food want;
## a client's store made from it gives the same prices as the server's.
func test_econ_record_gives_the_servers_prices() -> void:
	var c := _castle_site()
	var gs := _service(c)
	gs.garrison_of(c)
	var st := gs.store_of(c.id)
	st.take(&"wheat", 5.0)
	st.pay(37)
	gs.food_of(c.id).set_fed(0.6)
	var v := gs.econ_version(c.id)
	var econ := gs.econ_record(c.id)
	assert_eq(int(econ["coin"]), st.coin)
	assert_almost_eq(float(econ["fed"]), 0.6, 0.0001)
	assert_almost_eq(float(econ["want"]), gs.food_want(c.id), 0.01)
	var client := EconomyCommands.store_from(econ, c)
	assert_eq(client.coin, st.coin)
	assert_almost_eq(client.food_value(), st.food_value(), 0.01)
	var mine := StoreWants.price_list(st, StoreWants.of_castle(), gs.food_want(c.id))
	var theirs := StoreWants.price_list(client, StoreWants.of_castle(), float(econ["want"]))
	assert_eq(theirs.keys().size(), mine.keys().size())
	for g: StringName in mine:
		assert_eq([theirs[g]["buy"], theirs[g]["sell"]], [mine[g]["buy"], mine[g]["sell"]], "the same price for %s on a client" % g)
	# Every change moves the version on; nothing else does.
	assert_eq(gs.econ_version(c.id), v)
	st.receive(3)
	assert_gt(gs.econ_version(c.id), v, "the purse")
	v = gs.econ_version(c.id)
	st.add(&"turnip", 1.0)
	assert_gt(gs.econ_version(c.id), v, "the goods")
	v = gs.econ_version(c.id)
	gs.food_of(c.id).set_fed(0.6)
	assert_eq(gs.econ_version(c.id), v, "fed unchanged")
	gs.food_of(c.id).ease(0.0, 0.5)
	assert_gt(gs.econ_version(c.id), v, "fed")
	# Through the client's record (EntitySync).
	var sync := EntitySync.new(null)
	var r := EntitySync.castle_record(c.id, gs.garrison_of(c), null, gs.econ_record(c.id), gs.econ_version(c.id))
	sync.apply_castle_record(r)
	assert_eq(int((sync.castles[c.id]["econ"] as Dictionary)["coin"]), st.coin)
	assert_eq(int(sync.castles[c.id]["econ_version"]), gs.econ_version(c.id))
	sync.apply_castle_record(EntitySync.castle_record(c.id, gs.garrison_of(c), null))
	assert_true(sync.castles[c.id].has("econ"), "a record without economy keeps the last")
	sync.free()

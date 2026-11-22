extends GutTest
## Phase 29 task 1: coin purses and prices. PriceRules (factor, middle,
## buy and sell), StoreWants (a farm sells what it makes, a castle wants
## food as one need), purses (pay, refuse, saved only when changed) and the
## goods' base prices. See docs/design/economy.md, "Phase 29".


func _farm_site(style: StringName) -> FarmSite:
	var f := FarmSite.new()
	f.def = FarmDef.by_id(style)
	f.id = &"a/0"
	f.castle_id = &"a"
	f.layout_seed = 7
	return f


func _castle_site() -> CastleSite:
	var c := CastleSite.new()
	c.def = CastleDef.by_id(&"fort")
	c.id = &"a"
	return c


func test_factor() -> void:
	assert_almost_eq(PriceRules.factor(10.0, 10.0), 1.0, 0.0001, "holding what it wants: base")
	assert_almost_eq(PriceRules.factor(0.0, 3.0), 2.0, 0.0001, "none of 3 wanted: twice")
	assert_eq(PriceRules.factor(0.0, 100.0), PriceRules.MAX_FACTOR, "clamped up")
	assert_eq(PriceRules.factor(1000.0, 0.0), PriceRules.MIN_FACTOR, "a glut: clamped down")
	assert_almost_eq(PriceRules.factor(0.0, 0.0), 1.0, 0.0001, "nothing held nor wanted: base")
	assert_true(PriceRules.factor(5.0, 10.0) > PriceRules.factor(8.0, 10.0), "the less it holds, the dearer")
	assert_almost_eq(PriceRules.factor(-5.0, -5.0), 1.0, 0.0001, "negative counts as 0")


func test_buy_and_sell() -> void:
	assert_eq(PriceRules.buy_price(10.0), 11, "asks 10 % over the middle")
	assert_eq(PriceRules.sell_price(10.0), 9, "pays 10 % under")
	assert_eq(PriceRules.buy_price(3.0), 4, "rounded up")
	assert_eq(PriceRules.sell_price(3.0), 2, "rounded down")
	assert_eq(PriceRules.buy_price(0.2), 1, "at least 1")
	assert_eq(PriceRules.sell_price(0.2), 1, "at least 1 while it wants it")
	assert_eq(PriceRules.sell_price(10.0, false), 0, "it does not buy what it does not want")
	for m in [0.5, 1.0, 2.7, 6.0, 19.9]:
		assert_true(PriceRules.buy_price(m) >= PriceRules.sell_price(m), "buy ≥ sell at %s" % m)


func test_a_farm_sells_what_it_makes() -> void:
	var farm := FarmDef.by_id(&"farm")
	var made := StoreWants.made_by(farm)
	assert_eq(made, [&"cabbage", &"carrot", &"eggs", &"milk", &"turnip", &"wheat"] as Array[StringName], "pens' produce and crops' yields (pigs give nothing)")
	assert_true(StoreWants.made_by(FarmDef.by_id(&"dairy")).has(&"wool"), "a dairy's sheep give wool")
	var wants := StoreWants.of_farm(farm)
	assert_eq(float(wants[&"wheat"]), 0.0, "it makes wheat")
	assert_eq(float(wants[&"barley"]), StoreWants.FARM_WANT, "it eats barley it does not make")
	assert_eq(float(wants[&"wool"]), 0.0, "wool is not food")
	var w := FarmWork.of(_farm_site(&"farm"), 0)
	var list := StoreWants.price_list(w.store, wants)
	assert_eq(int(list[&"wheat"]["sell"]), 0, "it does not buy its own wheat")
	var empty_buy := int(list[&"wheat"]["buy"])
	w.store_add(&"wheat", 30.0)
	list = StoreWants.price_list(w.store, wants)
	assert_true(int(list[&"wheat"]["buy"]) < empty_buy, "a full barn sells wheat cheaper")
	assert_almost_eq(float(list[&"wheat"]["price"]), GoodDef.by_id(&"wheat").base_price * PriceRules.MIN_FACTOR, 0.0001)
	assert_true(int(list[&"barley"]["sell"]) >= 1, "it buys barley")


func test_a_castle_wants_food_as_one_need() -> void:
	var st := FarmStore.new(300, 400)
	var wants := StoreWants.of_castle()
	assert_eq(float(wants[&"wool"]), StoreWants.CASTLE_WANT)
	assert_false(wants.has(&"wheat"), "food is not priced by units")
	var hungry := StoreWants.price_list(st, wants, 300.0)
	assert_almost_eq(float(hungry[&"wheat"]["price"]), GoodDef.by_id(&"wheat").base_price * PriceRules.MAX_FACTOR, 0.0001, "no food: every food dear")
	assert_almost_eq(float(hungry[&"beef"]["price"]), GoodDef.by_id(&"beef").base_price * PriceRules.MAX_FACTOR, 0.0001)
	st.add(&"turnip", 25.0)  # 25 × 12 food = 300
	var fed := StoreWants.price_list(st, wants, 300.0)
	assert_almost_eq(float(fed[&"wheat"]["price"]), GoodDef.by_id(&"wheat").base_price, 0.01, "turnips make wheat cheaper too: one need")
	assert_true(int(fed[&"eggs"]["sell"]) >= 1, "a castle buys food")
	assert_eq(int(fed[&"wool"]["sell"]) >= 1, true, "and wool")


func test_every_good_has_a_price() -> void:
	var ids := ContentRegistry.ids("goods")
	assert_true(ids.size() >= 12)
	var list := StoreWants.price_list(FarmStore.new(100), StoreWants.of_castle(), 100.0)
	assert_eq(list.size(), ids.size(), "every good priced, held or not")
	for id: String in ids:
		var g := GoodDef.by_id(StringName(id))
		assert_true(g.base_price > 0.0, "%s has a base price" % id)
		assert_true(g.problems().is_empty(), str(g.problems()))
		assert_true(int(list[g.id]["buy"]) >= 1)
	var bad := GoodDef.new()
	bad.id = &"bad"
	bad.base_price = 0.0
	assert_false(bad.problems().is_empty(), "a good with no price is caught")
	assert_true(GoodDef.by_id(&"beef").base_price > GoodDef.by_id(&"wheat").base_price, "meat is dear")


func test_purses() -> void:
	var st := FarmStore.new(100, 50)
	assert_eq(st.coin, 50)
	assert_false(st.coin_differs())
	assert_false(st.pay(60), "cannot pay more than it holds")
	assert_eq(st.coin, 50)
	assert_true(st.pay(20))
	st.receive(5)
	st.receive(-9)
	assert_eq(st.coin, 35, "a negative receipt is nothing")
	assert_true(st.coin_differs())
	st.add(&"wheat", 100.0)
	assert_eq(st.total(), 100.0, "coin takes no room")
	assert_eq(FarmDef.by_id(&"grain").start_coin, 80)
	assert_eq(CastleDef.by_id(&"castle").start_coin, 800)


func test_a_farm_purse_is_saved_only_when_changed() -> void:
	var site := _farm_site(&"farm")
	var w := FarmWork.of(site, 0)
	assert_eq(w.store.coin, 60, "the style's start")
	assert_false(w.differs())
	assert_false(w.to_save().has("coin"))
	assert_eq(w.coin_add(-100), -60, "no further than it holds")
	assert_eq(w.store.coin, 0)
	assert_true(w.differs(), "a changed purse is saved")
	w.coin_add(25)
	var rec := w.to_save()
	assert_eq(int(rec["coin"]), 25)
	var w2 := FarmWork.of(site, 0)
	w2.from_save(rec)
	assert_eq(w2.store.coin, 25)
	var w3 := FarmWork.of(site, 0)
	w3.from_save({"store": {}})
	assert_eq(w3.store.coin, 60, "an old record without coin keeps the start")


func test_a_castle_purse_is_saved_only_when_changed() -> void:
	var sim := FaunaSim.new(CreatureTerrain.new())
	var gs := GarrisonService.new(sim)
	var c := _castle_site()
	gs.extra.append(c)
	assert_eq(gs.store_of(c.id).coin, 400, "a fort starts with 400")
	assert_true(gs.to_save().is_empty(), "an untouched purse is not saved")
	gs.store_of(c.id).pay(150)
	var rec := gs.to_save()
	assert_eq(int(rec["a"]["coin"]), 250)
	assert_false(rec["a"].has("store"), "an empty store is not saved")
	var gs2 := GarrisonService.new(sim)
	gs2.extra.append(c)
	gs2.from_save(rec)
	assert_eq(gs2.store_of(c.id).coin, 250)

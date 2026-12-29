extends Scenario
## Phase 29 task 4: castle food, prices and coin at the fort by the start
## (seed 1). The fort's store starts with its start stock (`castle food`
## shows the days it lasts); emptied by the console, every food costs twice
## its base there (`prices`). Two soldiers die and the clock jumps 13 hours
## with no cart: the fort goes hungry and regrows slower (`castle regrow`).
## A farm cart arrives: the farm's purse grows by the load's price, the
## fort's falls; over the next hours the fort is fed better again. See
## docs/design/economy.md, "Phase 29".
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []


func timeout_seconds() -> float:
	return 180.0


func wants_farms() -> bool:
	return true


func run() -> void:
	var w := world()
	var s := main().session
	var fauna := s.fauna
	var gs := fauna.garrisons
	DebugConsole.execute("grow adult")
	DebugConsole.execute("garrison on")
	DebugConsole.execute("time 19")  # after the day's carts and rent
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	# The nearest castle (the one `castle regrow` acts on) and its nearest farm.
	var at := dragon().global_position
	var site := w.castle_sites().nearest(at, FarmCommands.LOOK)
	var farm: FarmSite = null
	if site != null:
		for f in w.farm_sites().farms_of(site):
			if farm == null or CastleSites.flat(f.centre, at) < CastleSites.flat(farm.centre, at):
				farm = f
	check(farm != null, "A farm near the start")
	if farm == null:
		return
	note("castle", site.describe())
	var g := gs.garrison_of(site)
	await wait_seconds(2.0)  # the fort is looked at: its clock of meals starts
	var food := gs.food_of(site.id)
	var st := gs.store_of(site.id)
	var need := CastleFood.need_per_day(g)
	note("start_store", st.describe())
	check(need > 0.0 and st.food_value() >= need * (site.def.start_food_days - 0.2),
			"The fort starts with ~%d days of food (%.0f, %.0f a day)" % [site.def.start_food_days, st.food_value(), need])
	var said := DebugConsole.execute("castle food %s" % site.id)
	note("castle_food", said)
	check(said.contains("lasts"), "`castle food` shows how long the store lasts")
	var wheat_before := _middle(s, st, site, &"wheat")

	# Emptied: every food at twice its base.
	said = DebugConsole.execute("castle store empty %s" % site.id)
	note("store_empty", said)
	check(st.food_value() == 0.0, "`castle store empty` empties it (%s)" % st.describe())
	said = DebugConsole.execute("prices %s" % site.id)
	note("prices_empty", said)
	var list := EconomyCommands.price_list(st, site, s)
	var doubled := true
	for good: StringName in list:
		var def := GoodDef.by_id(good)
		if def.is_food() and def.value() > 0.0:
			doubled = doubled and is_equal_approx(float(list[good]["price"]), def.base_price * PriceRules.MAX_FACTOR)
	check(doubled, "Every food costs twice its base at the empty fort")
	check(_middle(s, st, site, &"wheat") > wheat_before, "Wheat dearer than at the start (%.2f, was %.2f)" % [_middle(s, st, site, &"wheat"), wheat_before])

	# Two soldiers die; 13 hours pass with no cart: hungry.
	var killed := 0
	fauna.paused = true
	for cid: int in gs.live_of(site.id).keys():
		var c := fauna.sim.get_creature(cid)
		if killed < 2 and c != null and c.def is HumanDef and c.def.id == &"footman":
			fauna.damage(cid, 1.0e6, -dragon().net_id)
			killed += 1
	fauna.paused = false
	# The rest fall where nobody sees (not live this far from the fort).
	var off: Array[StringName] = []
	while killed + off.size() < 2 and int(gs.unspawned(site).get(&"footman", 0)) > off.size():
		off.append(&"footman")
	gs.strike_off(site, off)
	killed += off.size()
	await wait_seconds(1.0)
	note("garrison", g.describe())
	check(killed == 2 and g.regrowing(), "Two footmen dead: the fort regrows (%s)" % g.describe())
	DebugConsole.execute("time 8")
	await wait_seconds(2.0)
	note("hungry", food.describe())
	check(food.fed < 0.7, "13 hours with an empty store: hungry (%s)" % food.describe())
	check(food.regrow_ratio() < 0.8, "A hungry fort regrows slower (× %.2f)" % food.regrow_ratio())
	said = DebugConsole.execute("castle food %s" % site.id)
	note("castle_food_hungry", said)
	var before := g.regrow
	said = DebugConsole.execute("castle regrow 0.1")
	note("regrow_hungry", said)
	check(said.contains("hungry"), "`castle regrow` runs at the hungry pace")
	check(absf((g.regrow - before) - 0.1 * food.regrow_ratio() * g.groups()) < 0.02 or g.regrow < before,
			"Regrowth progress at the hungry rate (%.3f -> %.3f)" % [before, g.regrow])

	# A cart: the farm is paid at the fort's (dear) price.
	var work := fauna.farm_work.work_of(farm)
	work.store.goods.clear()
	work.store_add(&"wheat", 20.0)
	var farm_coin := work.store.coin
	var fort_coin := st.coin
	var sell := int(list[&"wheat"]["sell"])
	var load := work.send_load(float(fauna.sim.hours.call()))
	note("load", load)
	var units := 0
	for e: Array in load:
		units += int(e[1])
	note("purses", [farm_coin, work.store.coin, fort_coin, st.coin])
	check(units > 0 and work.store.coin - farm_coin == units * sell,
			"The farm is paid %d × %d for its load (%d -> %d)" % [units, sell, farm_coin, work.store.coin])
	check(fort_coin - st.coin == work.store.coin - farm_coin, "The fort pays the same (%d -> %d)" % [fort_coin, st.coin])
	var fed_low := food.fed
	DebugConsole.execute("time 14")
	await wait_seconds(2.0)
	note("fed_after_cart", food.describe())
	check(food.fed > fed_low, "Fed again over the next hours (%.2f -> %.2f)" % [fed_low, food.fed])
	note("prices_after", DebugConsole.execute("prices %s" % site.id))


func _middle(s: Session, st: FarmStore, site: CastleSite, good: StringName) -> float:
	return float(EconomyCommands.price_list(st, site, s)[good]["price"])

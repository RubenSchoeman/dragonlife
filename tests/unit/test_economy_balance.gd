extends GutTest
## Phase 29 task 4: balance of castle food and coin, worked out off-screen
## the way the server does for castles and farms nobody is near (the castle
## eats once an in-game hour, its farms brought to the clock first, their
## carts selling loads, rent at 18:00). See docs/design/economy.md,
## "Phase 29".


func _castle_site(style: StringName, id: StringName = &"a") -> CastleSite:
	var c := CastleSite.new()
	c.def = CastleDef.by_id(style)
	c.id = id
	return c


func _farm_site(id: StringName, style: StringName, castle: StringName = &"a") -> FarmSite:
	var f := FarmSite.new()
	f.def = FarmDef.by_id(style)
	f.id = id
	f.castle_id = castle
	f.layout_seed = hash(id)
	for i in f.def.plots:
		f.plots.append(FarmPlot.new())
	f.plots_laid = true
	return f


## A castle of `castle_style` with farms of `farm_styles`, wired as on the
## server: [GarrisonService, FarmWorkService, CastleSite, farms].
func _world(castle_style: StringName, farm_styles: Array) -> Array:
	var c := _castle_site(castle_style)
	var gs := GarrisonService.new(FaunaSim.new(CreatureTerrain.new()))
	gs.extra.append(c)
	var fw := FarmWorkService.new(null, null)
	var farms: Array[FarmSite] = []
	for i in farm_styles.size():
		farms.append(_farm_site(StringName("a/%d" % i), StringName(farm_styles[i])))
	fw.extra.append_array(farms)
	fw.castle_store = gs.buy_load
	fw.castle_coin = gs.rent_in
	gs.farm_styles = fw.styles_of
	gs.farms_advance = fw.advance_farms_of
	gs.garrison_of(c)
	gs.eat(c.id, 0.0)
	fw.advance_farms_of(c, 0.0)
	return [gs, fw, c, farms]


## Runs `days` in-game days, an hour at a time. Returns the lowest `fed`
## seen after day `from_day`, and the day `fed` first fell under 0.25 (-1:
## never).
func _run(parts: Array, days: int, from_day: int = 1) -> Dictionary:
	var gs: GarrisonService = parts[0]
	var c: CastleSite = parts[2]
	var lowest := 1.0
	var starving := -1.0
	for hour in range(1, days * 24 + 1):
		gs.eat(c.id, float(hour))
		var fed := gs.food_of(c.id).fed
		if hour >= from_day * 24:
			lowest = minf(lowest, fed)
		if starving < 0.0 and fed < 0.25:
			starving = hour / 24.0
	return {"lowest": lowest, "starving": starving, "fed": gs.food_of(c.id).fed}


func _purses(parts: Array) -> Array[FarmStore]:
	var out: Array[FarmStore] = [(parts[0] as GarrisonService).store_of((parts[2] as CastleSite).id)]
	for f: FarmSite in parts[3]:
		out.append((parts[1] as FarmWorkService).work_of(f).store)
	return out


func _coin(parts: Array) -> int:
	var n := 0
	for st in _purses(parts):
		n += st.coin
	return n


func test_a_fort_with_one_farm_stays_fed() -> void:
	for style: StringName in [&"farm", &"grain", &"dairy"]:
		var parts := _world(&"fort", [style])
		var r := _run(parts, 10)
		gut.p("fort + %s: lowest fed %.2f, at the end %.2f, store %s" % [style, r["lowest"], r["fed"],
				(parts[0] as GarrisonService).store_of(&"a").describe()])
		assert_gte(float(r["lowest"]), 0.9, "a fort with one %s stays fed over 10 days" % style)


func test_a_castle_with_one_farm_of_three_goes_hungry() -> void:
	var parts := _world(&"castle", [&"farm"])
	var r := _run(parts, 10, 5)
	gut.p("castle + one farm: fed %.2f after 10 days (lowest from day 5 %.2f)" % [r["fed"], r["lowest"]])
	assert_lt(float(r["fed"]), 0.7, "a stone castle with one farm goes hungry")
	var full := _world(&"castle", [&"farm", &"grain", &"dairy"])
	var rf := _run(full, 10)
	gut.p("castle + three farms: lowest fed %.2f" % rf["lowest"])
	assert_gte(float(rf["lowest"]), 0.9, "with its three farms it stays fed")


func test_a_fort_without_farms_starves_in_about_three_days() -> void:
	var parts := _world(&"fort", [])
	var r := _run(parts, 8)
	gut.p("fort without farms: fed under 0.25 on day %.1f" % r["starving"])
	assert_between(float(r["starving"]), 3.0, 5.0, "its start stock lasts ~3 days, then it starves")
	assert_lt(float(r["fed"]), 0.05)


func test_coin_conserved_and_purses_bounded_over_twenty_days() -> void:
	# Forts have 1-2 farms, stone castles 2-3 (CastleDef.farms_min..max).
	for setup: Array in [[&"fort", [&"farm"]], [&"fort", [&"grain"]], [&"fort", [&"grain", &"dairy"]],
			[&"castle", [&"farm", &"dairy"]], [&"castle", [&"farm", &"grain", &"dairy"]]]:
		var parts := _world(setup[0], setup[1])
		var start := _coin(parts)
		var purses := _purses(parts)
		var gs: GarrisonService = parts[0]
		var c: CastleSite = parts[2]
		var most := {}
		for hour in range(1, 20 * 24 + 1):
			gs.eat(c.id, float(hour))
			for i in purses.size():
				most[i] = maxi(int(most.get(i, 0)), purses[i].coin)
		var line := PackedStringArray()
		for i in purses.size():
			var st := purses[i]
			line.append("%d/%d (most %d)" % [st.coin, st.start_coin, most[i]])
			assert_true(st.coin >= 0 and int(most[i]) <= 5 * st.start_coin,
					"%s %s: purse %d within 0..5 × its start %d (now %d, most %d)" % [setup[0], setup[1], i, st.start_coin, st.coin, most[i]])
		gut.p("%s %s after 20 days: purses %s, fed %.2f" % [setup[0], setup[1], ", ".join(line), gs.food_of(c.id).fed])
		assert_eq(_coin(parts), start, "%s %s: no coin made or lost" % [setup[0], setup[1]])

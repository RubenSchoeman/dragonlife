extends GutTest
## The numbers of raising a family hang together (Phase 10 task 7, content
## check for every species): incubation (an egg needs its parents, but a
## parent may leave it for a short hunt), the feeding load (how many pieces
## of its young's food a hatchling and a juvenile eat in a day, and whether
## the mate's trips cover them) and the time to raise a hatchling until it
## leaves. Prints the table it checks. See docs/design/nesting.md,
## "Balance".

## Real seconds of one in-game day at time scale 1.
var _day := WorldClock.new().day_length


func _hours_to_real_minutes(hours: float) -> float:
	return hours / 24.0 * _day / 60.0


func test_incubation() -> void:
	var egg := GrowthRules.egg()
	var hatch_hours := GrowthRules.by_id(&"hatchling").from_day * 24.0
	for id in ContentRegistry.ids(&"dragons"):
		var species := DragonDef.load_by_id(id)
		var bare := BroodRules.keep_hours(species, 0.5)
		var full := BroodRules.keep_hours(species, 1.5)
		gut.p("%s: hatches after %.1f h (%.0f real min); keeps warm alone %.1f h in a poor nest, %.1f h in a full one (%.0f real min)" % [id,
				hatch_hours, _hours_to_real_minutes(hatch_hours), bare, full, _hours_to_real_minutes(full)])
		assert_true(egg.is_egg)
		assert_lt(bare, hatch_hours, "%s: alone in a poor nest an egg does not hatch: it needs its parents" % id)
		assert_gt(full, BroodRules.WARM_HOURS * 2.0, "%s: in a full nest a parent may leave it for a while" % id)
		assert_gte(_hours_to_real_minutes(full), 1.0, "%s: that while is a real minute at least (a short hunt)" % id)
		assert_lt(BroodRules.WARM_HOURS, BroodRules.keep_hours(species, BroodRules.WORTH_MIN),
				"%s: a parent warms an egg faster than it cools in the worst nest" % id)


func test_feeding_load() -> void:
	for id in ContentRegistry.ids(&"dragons"):
		var species := DragonDef.load_by_id(id)
		for food_id in (species.young_foods if not species.young_foods.is_empty() else [species.mother_food]):
			var food := FoodDef.load_by_id(food_id)
			assert_not_null(food, "%s: young food %s exists" % [id, food_id])
		var food := FoodDef.load_by_id(species.young_foods[0] if not species.young_foods.is_empty() else species.mother_food)
		var mother_food := FoodDef.load_by_id(species.mother_food)
		if food == null or mother_food == null:
			continue
		assert_true(BroodRules.eats(species, species.mother_food), "%s: the young eat what the mate brings" % id)
		for stage in GrowthRules.stages():
			if stage.is_egg or not stage.mother_feeds:
				continue
			var def := GrowthRules.grown_def(species, stage)
			# Stomachs a day, and pieces of its food (a whole piece each) a day.
			var stomachs := 24.0 * stage.hunger / BroodRules.HUNGER_HOURS
			var pieces := stomachs * def.max_food / food.food
			# One piece takes it from hungry to full how many hours?
			var piece_hours := minf(food.food / def.max_food, 1.0) * BroodRules.HUNGER_HOURS / stage.hunger
			# What a mate's trip brings against what it uses up till the next.
			var brought := stage.mother_portions * mother_food.food / def.max_food
			var used := MotherBrain.FEED_INTERVAL_HOURS * stage.hunger / BroodRules.HUNGER_HOURS
			gut.p("%s %s: %.1f stomachs a day = %.1f pieces of %s; one piece lasts %.1f h (%.1f real min); a mate's trip brings %.2f, it uses %.2f" % [id,
					stage.id, stomachs, pieces, food.id, piece_hours, _hours_to_real_minutes(piece_hours), brought, used])
			assert_lte(pieces, 4.0, "%s %s: parents without a mate hunt at most 4 pieces a day per young (%.1f)" % [id, stage.id, pieces])
			assert_gte(_hours_to_real_minutes(piece_hours), 4.0, "%s %s: a piece keeps it fed for some real minutes" % [id, stage.id])
			assert_gt(brought, used, "%s %s: the mate's trips keep up with it" % [id, stage.id])
			# Hungry to starving gives the parents time to bring food.
			var to_starve := (1.0 - BroodRules.HUNGRY_AT) * BroodRules.HUNGER_HOURS / stage.hunger + BroodRules.STARVE_HOURS
			assert_gt(to_starve, MotherBrain.FEED_INTERVAL_HOURS * 2.0, "%s %s: from hungry to starved dead takes longer than two trips" % [id, stage.id])


func test_time_to_raise_a_hatchling() -> void:
	var hatch := GrowthRules.by_id(&"hatchling").from_day
	var leaves := INF
	var adult := GrowthRules.adult(GrowthRules.stages()).from_day
	for stage in GrowthRules.stages():
		if stage.leaves_nest:
			leaves = minf(leaves, stage.from_day)
	assert_lt(leaves, INF, "some stage leaves the nest")
	var days := leaves - hatch
	var minutes := days * _day / 60.0
	gut.p("A hatchling is raised in %.1f days (%.0f real minutes at time scale 1); a new clutch every %.0f days; grown to lay at day %.0f" % [days,
			minutes, BroodRules.CLUTCH_WAIT_DAYS, adult])
	assert_between(minutes, 45.0, 150.0, "raising a hatchling is an evening's play")
	assert_lt(BroodRules.CLUTCH_WAIT_DAYS, days, "a new clutch may come while the last is still at home (a busy nest)")
	assert_gt(BroodRules.CLUTCH_WAIT_DAYS, GrowthRules.by_id(&"juvenile").from_day - hatch,
			"but not before the last clutch can walk with its parents")

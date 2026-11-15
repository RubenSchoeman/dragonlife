extends GutTest
## The numbers of a young dragon's life hang together (content check): for
## every species and every stage the mother feeds, her food covers what the
## young one uses up between her trips and fits in its bar, a hatchling has
## time to walk to water, and growing up takes a sensible time.
## See docs/design/life_cycle.md, "Play-test and balance".

## Real seconds of one in-game day at time scale 1.
var _day := WorldClock.new().day_length


func _fed_stages() -> Array[GrowthStageDef]:
	var out: Array[GrowthStageDef] = []
	for s in GrowthRules.stages():
		if s.mother_feeds and not s.is_egg:
			out.append(s)
	return out


func test_mother_food_covers_the_young() -> void:
	var between_trips := MotherBrain.FEED_INTERVAL_HOURS / 24.0 * _day
	var busiest: float = VitalsActivity.DRAIN.max()
	assert_gt(_fed_stages().size(), 0, "some stage is fed")
	for id in ContentRegistry.ids(&"dragons"):
		var species := DragonDef.load_by_id(id)
		var food := FoodDef.load_by_id(species.mother_food)
		assert_not_null(food, "%s: mother_food %s exists" % [id, species.mother_food])
		if food == null:
			continue
		for stage in _fed_stages():
			var def := GrowthRules.grown_def(species, stage)
			var share := stage.mother_portions * food.food
			var used := def.food_drain * busiest * between_trips
			var label := "%s %s" % [id, stage.id]
			assert_gt(stage.mother_portions, 0.0, "%s: gets a share" % label)
			assert_gt(share, used * 1.5, "%s: a share (%.0f) covers a busy wait for the next (%.1f)" % [label, share, used])
			assert_lte(share, def.max_food, "%s: a share (%.0f) fits in its bar (%.0f)" % [label, share, def.max_food])
			assert_gte(share, def.max_food * 0.5, "%s: a share fills at least half its bar" % label)
			assert_gt(GuardianService.FOOD_ROT_SECONDS, between_trips, "%s: the food keeps until the next trip" % label)


func test_young_do_not_starve_quickly() -> void:
	for id in ContentRegistry.ids(&"dragons"):
		var species := DragonDef.load_by_id(id)
		for stage in _fed_stages():
			var def := GrowthRules.grown_def(species, stage)
			var food_minutes := def.max_food / def.food_drain / 60.0
			var water_minutes := def.max_water / def.water_drain / 60.0
			assert_between(food_minutes, 15.0, 40.0, "%s %s: full to hungry at rest in %.0f min" % [id, stage.id, food_minutes])
			assert_between(water_minutes, 10.0, 30.0, "%s %s: full to thirsty at rest in %.0f min" % [id, stage.id, water_minutes])
			# A nestling mostly walks to water: there and back many times over.
			if stage.starts_in_nest:
				var walk := 2.0 * NestSites.WATER_RANGE / def.walk_speed / 60.0
				assert_lt(walk * 3.0, water_minutes, "%s %s: to the furthest water and back takes %.1f min" % [id, stage.id, walk])


func test_growing_up_takes_a_sensible_time() -> void:
	var stages := GrowthRules.stages()
	var egg := GrowthRules.egg()
	assert_not_null(egg)
	var hatch_minutes := GrowthRules.hatch_day(egg) * _day / 60.0
	assert_between(hatch_minutes, 1.0, 5.0, "an egg hatches in %.1f min" % hatch_minutes)
	# Young wings tire fast: real flight (an adult's stamina costs) comes later.
	var strong_wings := INF
	for s in stages:
		if s.can_fly and s.flight_cost <= 1.0:
			strong_wings = minf(strong_wings, s.from_day)
	var weak_minutes := strong_wings * _day / 60.0
	assert_between(weak_minutes, 60.0, 150.0, "it flies freely after %.0f min" % weak_minutes)
	var adult_hours := GrowthRules.adult(stages).from_day * _day / 3600.0
	assert_between(adult_hours, 2.0, 5.0, "adult after %.1f h of play" % adult_hours)
	for i in range(1, stages.size()):
		assert_gt(stages[i].from_day, stages[i - 1].from_day, "%s comes after %s" % [stages[i].id, stages[i - 1].id])
		if not stages[i - 1].is_egg:
			assert_gte(stages[i].size, stages[i - 1].size, "%s is not smaller" % stages[i].id)
			assert_lte(stages[i].hunger, stages[i - 1].hunger, "%s is not hungrier" % stages[i].id)

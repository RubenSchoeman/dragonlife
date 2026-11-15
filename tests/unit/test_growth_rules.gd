extends GutTest
## Growing up (GrowthRules, content/growth/): stages by age, grown numbers
## and abilities, vitals keeping their share. See docs/design/life_cycle.md.


func _stage(id: StringName) -> GrowthStageDef:
	return GrowthRules.by_id(id)


func test_stages_are_in_age_order_and_end_with_an_adult() -> void:
	var list := GrowthRules.stages()
	assert_gt(list.size(), 2)
	for i in range(1, list.size()):
		assert_gt(list[i].from_day, list[i - 1].from_day, "%s after %s" % [list[i].id, list[i - 1].id])
	var adult := list[-1]
	assert_eq(adult.id, &"adult")
	for f: String in ["size", "health", "capacity", "hunger", "stamina", "speed", "strength", "dig", "ability", "sink"]:
		assert_eq(float(adult.get(f)), 1.0, "adult %s is 1" % f)
	assert_true(adult.can_fly)


func test_stage_for_age() -> void:
	assert_eq(GrowthRules.stage_for(0.5).id, &"hatchling")
	assert_eq(GrowthRules.stage_for(2.0).id, &"juvenile")
	assert_eq(GrowthRules.stage_for(4.99).id, &"juvenile")
	assert_eq(GrowthRules.stage_for(7.0).id, &"adolescent")
	assert_eq(GrowthRules.stage_for(500.0).id, &"adult")
	assert_eq(GrowthRules.next_stage(_stage(&"juvenile")).id, &"adolescent")
	assert_null(GrowthRules.next_stage(_stage(&"adult")))


func test_stage_for_with_made_up_stages() -> void:
	var a := GrowthStageDef.new()
	a.id = &"a"
	var b := GrowthStageDef.new()
	b.id = &"b"
	b.from_day = 3.0
	var list: Array[GrowthStageDef] = [a, b]
	assert_eq(GrowthRules.stage_for(2.9, list).id, &"a")
	assert_eq(GrowthRules.stage_for(3.0, list).id, &"b")
	assert_eq(GrowthRules.adult([] as Array[GrowthStageDef]).size, 1.0, "fallback adult")


func test_age_step_follows_time_scale_and_growth_speed() -> void:
	assert_almost_eq(GrowthRules.age_step(1200.0, 1.0, 1.0, 1200.0), 1.0, 0.0001, "a day per day")
	assert_almost_eq(GrowthRules.age_step(60.0, 20.0, 1.0, 1200.0), 1.0, 0.0001, "time scale")
	assert_almost_eq(GrowthRules.age_step(60.0, 1.0, 2.0, 1200.0), 0.1, 0.0001, "growth speed")
	assert_eq(GrowthRules.age_step(60.0, 1.0, 0.0, 1200.0), 0.0, "growth off")


func test_adult_numbers_equal_the_species() -> void:
	var fire := DragonDef.load_by_id(&"fire")
	var grown := GrowthRules.grown_def(fire, _stage(&"adult"))
	assert_eq(grown.id, fire.id)
	for f: StringName in GrowthRules.LENGTHS + GrowthRules.SPEEDS + GrowthRules.HEALTH + GrowthRules.CAPACITY + GrowthRules.STRENGTH:
		assert_almost_eq(float(grown.get(f)), float(fire.get(f)), 0.0001, String(f))


func test_hatchling_is_small_weak_and_slow() -> void:
	var earth := DragonDef.load_by_id(&"earth")
	var h := _stage(&"hatchling")
	var g := GrowthRules.grown_def(earth, h)
	assert_almost_eq(g.body_length, earth.body_length * h.size, 0.0001)
	assert_almost_eq(g.head_length, earth.head_length * h.size * h.head_scale, 0.0001, "big head")
	assert_almost_eq(g.max_health, earth.max_health * h.health, 0.0001)
	assert_almost_eq(g.max_food, earth.max_food * h.capacity, 0.0001)
	assert_almost_eq(g.food_drain, earth.food_drain * h.capacity * h.hunger, 0.000001, "empties faster")
	assert_almost_eq(g.run_speed, earth.run_speed * h.speed, 0.0001)
	assert_almost_eq(g.bite_damage, earth.bite_damage * h.strength, 0.0001)
	assert_almost_eq(g.carry_capacity, earth.carry_capacity * h.strength, 0.0001)
	assert_almost_eq(g.dig_rate, earth.dig_rate * h.dig, 0.0001)
	assert_almost_eq(g.glide_sink, earth.glide_sink * h.sink, 0.0001)
	assert_true(h.can_fly, "a hatchling flies...")
	assert_almost_eq(g.flap_stamina, earth.flap_stamina * h.flight_cost, 0.0001, "...but tires fast")
	assert_almost_eq(g.model_scale, h.size, 0.0001, "the model's small offsets shrink too")
	assert_eq(earth.body_length, DragonDef.load_by_id(&"earth").body_length, "the species is not changed")


func test_grown_ability() -> void:
	var fire := AbilityDef.load_by_id(&"fire_breath")
	assert_null(GrowthRules.grown_ability(fire, _stage(&"hatchling")), "hatchlings have no ability")
	assert_null(GrowthRules.grown_ability(null, _stage(&"adult")))
	var j := _stage(&"juvenile")
	var a := GrowthRules.grown_ability(fire, j)
	assert_almost_eq(a.damage_per_second, fire.damage_per_second * j.ability, 0.0001)
	assert_almost_eq(a.reach, fire.reach * j.size, 0.0001)
	assert_almost_eq(a.energy_per_second, fire.energy_per_second * j.capacity, 0.0001, "bar empties in the same time")
	assert_eq(a.id, fire.id)


func test_vitals_keep_their_share_when_growing() -> void:
	var fire := DragonDef.load_by_id(&"fire")
	var v := Vitals.new(GrowthRules.grown_def(fire, _stage(&"hatchling")))
	v.food.set_value(v.food.max_value * 0.5)
	v.resize(GrowthRules.grown_def(fire, _stage(&"juvenile")))
	assert_almost_eq(v.food.max_value, fire.max_food * _stage(&"juvenile").capacity, 0.0001)
	assert_almost_eq(v.food.fraction(), 0.5, 0.0001)
	assert_true(v.health.is_full())


func test_dragon_set_stage() -> void:
	var fire := DragonDef.load_by_id(&"fire")
	var d := Dragon.new(fire, null, _stage(&"hatchling"))
	assert_null(d.ability, "no breath yet")
	assert_true(d.stage.starts_in_nest)
	assert_almost_eq(d.size(), 0.3, 0.0001)
	d.set_stage(_stage(&"adult"))
	assert_eq(d.def.run_speed, fire.run_speed)
	assert_eq(d.motion.def, d.def, "movement uses the grown numbers")
	assert_eq(d.ability.id, &"fire_breath")
	assert_eq(d.species, fire)
	d.free()


func test_egg_is_the_first_stage_and_hatches_into_a_hatchling() -> void:
	var egg := GrowthRules.egg()
	assert_not_null(egg)
	assert_true(egg.is_egg)
	assert_eq(GrowthRules.stages()[0], egg, "the egg comes first")
	assert_eq(GrowthRules.stage_for(0.0).id, egg.id)
	assert_eq(GrowthRules.stage_for(0.099).id, egg.id)
	assert_eq(GrowthRules.stage_for(0.1).id, &"hatchling")
	assert_almost_eq(GrowthRules.hatch_day(egg), 0.1, 0.0001)
	for s in GrowthRules.stages():
		if s != egg:
			assert_false(s.is_egg, "%s is not an egg" % s.id)


func test_an_egg_does_not_drain_move_or_breathe() -> void:
	var fire := DragonDef.load_by_id(&"fire")
	var egg := GrowthRules.egg()
	var d := GrowthRules.grown_def(fire, egg)
	assert_eq(d.food_drain, 0.0, "no hunger")
	assert_eq(d.water_drain, 0.0, "no thirst")
	assert_eq(d.run_speed, 0.0)
	assert_null(GrowthRules.grown_ability(AbilityDef.load_by_id(fire.ability), egg))
	assert_lt(d.max_health, fire.max_health * 0.4, "a little health")
	var v := Vitals.new(d)
	var food := v.food.value
	v.step(VitalsActivity.REST, WorldSettings.new().effective(), 60.0)
	assert_eq(v.food.value, food, "a minute as an egg costs no food")


func test_seconds_until() -> void:
	# 0.1 day of a 1200 s day at time scale 1: 120 s.
	assert_almost_eq(GrowthRules.seconds_until(0.0, 0.1, 1.0, 1.0, 1200.0), 120.0, 0.001)
	assert_almost_eq(GrowthRules.seconds_until(0.05, 0.1, 30.0, 1.0, 1200.0), 2.0, 0.001)
	assert_eq(GrowthRules.seconds_until(0.2, 0.1, 1.0, 1.0, 1200.0), 0.0, "already past")
	assert_true(is_inf(GrowthRules.seconds_until(0.0, 0.1, 1.0, 0.0, 1200.0)), "growth off")


func test_egg_dragon_ignores_its_keys_but_rocks() -> void:
	var fire := DragonDef.load_by_id(&"fire")
	var d := Dragon.new(fire, null, GrowthRules.egg())
	add_child_autofree(d)
	assert_true(d.is_egg())
	assert_null(d.ability)
	d.input.move = Vector2(0.0, 1.0)
	d.input.eat = true
	d.input.bite = true
	d.input.claw = true
	d._physics_process(1.0 / 60.0)
	assert_true(d.wobbling, "move keys rock the egg")
	assert_false(d.eating, "an egg cannot eat")
	assert_false(d.bite_pressed, "or bite")
	assert_false(d.claw_pressed, "or claw")
	d.set_stage(_stage(&"hatchling"))
	assert_false(d.is_egg(), "hatched")
	d._physics_process(1.0 / 60.0)
	assert_false(d.wobbling)


func test_rocking_an_egg_takes_a_second_off_each_rock() -> void:
	var egg := GrowthRules.egg()
	assert_almost_eq(egg.rock_seconds, 1.0, 0.0001)
	var day := 1200.0
	# One second of rocking: ROCK_RATE rocks, a second of hatching time each.
	var extra := GrowthRules.rock_step(egg, 1.0, 1.0, 1.0, day)
	assert_almost_eq(extra, GrowthRules.age_step(GrowthRules.ROCK_RATE, 1.0, 1.0, day), 0.000001)
	var plain := GrowthRules.seconds_until(0.0, GrowthRules.hatch_day(egg), 1.0, 1.0, day)
	var rocked := GrowthRules.seconds_until(extra, GrowthRules.hatch_day(egg), 1.0, 1.0, day)
	assert_almost_eq(plain - rocked, GrowthRules.ROCK_RATE, 0.001, "%.1f rocks take %.1f s off" % [GrowthRules.ROCK_RATE, plain - rocked])
	assert_eq(GrowthRules.rock_step(_stage(&"hatchling"), 1.0, 1.0, 1.0, day), 0.0, "only an egg rocks")


func test_young_wings_tire_fast() -> void:
	var fire := DragonDef.load_by_id(&"fire")
	var seconds := {}
	for id: StringName in [&"hatchling", &"juvenile", &"adult"]:
		var g := GrowthRules.grown_def(fire, _stage(id))
		seconds[id] = g.max_stamina / g.flap_stamina
	assert_lt(seconds[&"hatchling"], 4.0, "a hatchling flaps %.1f s" % seconds[&"hatchling"])
	assert_lt(seconds[&"hatchling"], seconds[&"juvenile"])
	assert_lt(seconds[&"juvenile"], seconds[&"adult"] * 0.5, "a juvenile flaps %.1f s" % seconds[&"juvenile"])

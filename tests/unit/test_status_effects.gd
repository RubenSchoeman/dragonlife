extends GutTest
## StatusEffects (burn, slow, push) and what abilities do to animals,
## corpses, plants and digging (AbilityRules).


## Flat ground at y = 0, with a lake (water 5 m deep) where x > 50.
class LakeTerrain:
	extends CreatureTerrain
	func sample(x: float, _z: float) -> Vector2:
		return Vector2(-5.0, 5.0) if x > 50.0 else Vector2(0.0, 0.0)


func _ab(id: StringName) -> AbilityDef:
	return AbilityDef.load_by_id(id)


func _fauna(id: StringName) -> FaunaDef:
	return ContentRegistry.get_def("fauna", id) as FaunaDef


func test_burn_hurts_for_its_time() -> void:
	var fx := StatusEffects.new()
	var fire := _ab(&"fire_breath")
	fx.apply(fire, Vector3.ZERO, Vector3.FORWARD, -3)
	assert_true(fx.is_burning())
	assert_eq(fx.burn_source, -3)
	var total := 0.0
	for i in 100:
		total += fx.step(0.1)
	assert_almost_eq(total, fire.effect_strength * fire.effect_seconds, 0.01, "5/s for 4 s")
	assert_false(fx.is_burning())
	fx.apply(fire, Vector3.ZERO, Vector3.FORWARD, 0, 0.5)
	assert_almost_eq(fx.burn_dps, fire.effect_strength * 0.5, 0.001, "times damage_dealt")


func test_burn_does_not_stack_but_lasts() -> void:
	var fx := StatusEffects.new()
	var fire := _ab(&"fire_breath")
	for i in 10:
		fx.apply(fire, Vector3.ZERO, Vector3.FORWARD)
		fx.step(0.1)
	assert_almost_eq(fx.burn_dps, fire.effect_strength, 0.001, "hit 10 times: still 5/s")
	assert_almost_eq(fx.burn_left, fire.effect_seconds - 0.1, 0.001, "and 4 s from the last hit")


func test_slow_then_back_to_normal() -> void:
	var fx := StatusEffects.new()
	var frost := _ab(&"frost_breath")
	fx.apply(frost, Vector3.ZERO, Vector3.FORWARD)
	assert_almost_eq(fx.speed_factor(), 0.3, 0.001)
	assert_eq(fx.flags(), StatusEffects.SLOWED)
	for i in 49:
		fx.step(0.1)
	assert_almost_eq(fx.speed_factor(), 0.3, 0.001, "still slow after 4.9 s")
	fx.step(0.2)
	assert_eq(fx.speed_factor(), 1.0, "normal after 5 s")
	assert_eq(fx.flags(), 0)


func test_push_goes_away_from_the_mouth_and_fades() -> void:
	var fx := StatusEffects.new()
	var water := _ab(&"water_jet")
	fx.apply(water, Vector3.ZERO, Vector3(1, -0.5, 0).normalized())
	var k := fx.knock_velocity()
	assert_almost_eq(k.length(), water.effect_strength, 0.001, "12 m/s")
	assert_gt(k.x, 0.0, "along the jet")
	assert_eq(k.y, 0.0, "not pushed into the ground")
	fx.step(water.effect_seconds * 0.5)
	assert_almost_eq(fx.knock_velocity().length(), water.effect_strength * 0.5, 0.001, "half way: half")
	fx.step(water.effect_seconds)
	assert_eq(fx.knock_velocity(), Vector3.ZERO)


func test_slowed_animal_runs_slower() -> void:
	var c := Creature.new(1, _fauna(&"deer"), 1.0, Vector3.ZERO)
	c.want_dir = Vector3(0, 0, -1)
	c.want_speed = c.def.run_speed
	c.effects.apply(_ab(&"frost_breath"), Vector3.ZERO, Vector3.FORWARD)
	for i in 40:
		CreatureMotion.step(c, CreatureTerrain.new(), 0.05)
	assert_almost_eq(c.speed, c.def.run_speed * 0.3, 0.01)


func test_pushed_animal_slides_but_not_into_deep_water() -> void:
	var c := Creature.new(1, _fauna(&"deer"), 1.0, Vector3(40, 0, 0))
	c.effects.apply(_ab(&"water_jet"), Vector3.ZERO, Vector3(1, 0, 0))
	for i in 20:
		CreatureMotion.step(c, LakeTerrain.new(), 0.05)
		c.effects.step(0.05)
	assert_gt(c.position.x, 41.5, "slid along the jet")
	assert_lt(c.position.x, 50.0, "but stops at the water")


func test_hit_animal_runs_away_from_the_hit() -> void:
	for id: StringName in [&"deer", &"wolf"]:
		var c := Creature.new(1, _fauna(id), 1.0, Vector3(10, 0, 0))
		c.effects.hit_from = Vector3.ZERO
		c.scared = 3.0
		CreatureBrain.think(c, CreatureSenses.new(), 0.25)
		assert_eq(c.state, Creature.State.FLEE, "%s flees" % id)
		assert_gt(c.want_dir.x, 0.9, "%s runs away from the fire" % id)
		assert_eq(c.want_speed, c.def.run_speed)


func test_burning_kills_in_the_sim_and_names_the_dragon() -> void:
	var sim := FaunaSim.new(CreatureTerrain.new())
	var rabbit := sim.spawn(_fauna(&"rabbit"), 1.0, Vector3.ZERO)
	rabbit.effects.apply(_ab(&"fire_breath"), Vector3(5, 0, 0), Vector3.FORWARD, -4)
	var died := {}
	for i in 100:
		for e in sim.step(0.05, [Vector3.ZERO], [], []):
			if e["type"] == "died":
				died = e
	assert_false(died.is_empty(), "a rabbit (%.0f hp) burns to death" % _fauna(&"rabbit").health_for(1.0))
	assert_eq(died.get("killer"), -4)


func test_cooking_adds_half_once() -> void:
	var item := FoodItem.new(1, FoodDef.load_by_id(&"meat"))
	item.fauna = &"deer"
	item.portions = 4.0
	assert_true(AbilityRules.cook(item))
	assert_almost_eq(item.portions, 6.0, 0.001)
	assert_false(AbilityRules.cook(item), "only once")
	assert_almost_eq(item.portions, 6.0, 0.001)
	assert_eq(item.shown, 1)
	var back := FoodItem.from_dict(item.to_dict())
	assert_true(back.cooked, "saved")


func test_freezing_puts_off_the_rot() -> void:
	var item := FoodItem.new(1, FoodDef.load_by_id(&"meat"))
	item.fauna = &"deer"
	item.rot_at = 700.0
	assert_true(AbilityRules.freeze(item, 100.0, 600.0))
	assert_almost_eq(item.rot_at, 1300.0, 0.001, "600 s more")
	assert_eq(item.look(100.0), 2)
	assert_eq(item.shown, 2)
	var v := item.version
	assert_false(AbilityRules.freeze(item, 100.1, 600.0), "already frozen")
	assert_almost_eq(item.rot_at, 1300.1, 0.001, "held frozen: the clock stays paused")
	assert_eq(item.version, v, "no news for clients")
	assert_false(item.is_rotten(1200.0))
	assert_eq(item.look(800.0), 0, "thawed after 600 s")
	var back := FoodItem.from_dict(item.to_dict())
	assert_almost_eq(back.frozen_until, item.frozen_until, 0.1, "saved")


func test_record_carries_the_look() -> void:
	var item := FoodItem.new(5, FoodDef.load_by_id(&"meat"))
	item.fauna = &"deer"
	item.shown = 2
	assert_eq(FoodItem.from_record(item.to_record()).shown, 2)


func test_plants_burnt_bare_and_watered_back() -> void:
	var h := PlantHarvest.new()
	var bush := FloraDef.new()
	bush.servings = 3.0
	bush.regrow_seconds = 600.0
	h.strip("k", bush, 10.0)
	assert_false(h.can_eat("k", bush, 10.0), "burnt bare")
	assert_true(h.regrow("k"), "watered")
	assert_almost_eq(h.left("k", bush, 10.0), 3.0, 0.001, "full again")
	assert_false(h.regrow("k"), "a full plant needs no water")


func test_shot_hit_and_splash() -> void:
	var rock := _ab(&"rock_spit")
	assert_true(AbilityRules.shot_hits(rock, Vector3.ZERO, Vector3(1.0, 0, 0), 0.5))
	assert_false(AbilityRules.shot_hits(rock, Vector3.ZERO, Vector3(3.0, 0, 0), 0.5))
	assert_true(AbilityRules.in_splash(rock, Vector3.ZERO, Vector3(1.9, 0, 0), 0.5), "1.5 m splash plus the body")
	assert_false(AbilityRules.in_splash(rock, Vector3.ZERO, Vector3(2.1, 0, 0), 0.5))


func test_dig_boost_only_for_earth_held_with_energy() -> void:
	var rock := _ab(&"rock_spit")
	assert_almost_eq(AbilityRules.dig_boost(rock, true, 50.0), 1.6, 0.001)
	assert_eq(AbilityRules.dig_boost(rock, false, 50.0), 1.0, "key not held")
	assert_eq(AbilityRules.dig_boost(rock, true, 0.1), 1.0, "empty bar")
	assert_eq(AbilityRules.dig_boost(_ab(&"fire_breath"), true, 50.0), 1.0, "fire has no boost")
	var earth := DragonDef.load_by_id(&"earth")
	var bps := earth.dig_rate * 1.6
	assert_almost_eq(AbilityRules.dig_boost_cost(rock, bps, 1.0) * bps, rock.energy_per_second, 0.001, "10 a second")
	var op := DigRules.bite(earth, Vector3.ZERO, Vector3(0, -2, 0), 1.6)
	assert_almost_eq(op.radius, earth.dig_radius * 1.6, 0.051, "bigger bites")


func test_slowed_dragon_flies_and_runs_slower() -> void:
	var def := DragonDef.load_by_id(&"fire")
	var m := DragonMotion.new(def)
	m.speed_factor = 0.3
	var input := DragonInput.new()
	input.move = Vector2(0, 1)
	input.sprint = true
	for i in 300:
		m.step(input, true, 0.0, 1.0 / 60.0)
	assert_almost_eq(m.horizontal_speed(), def.run_speed * 0.3, 0.05)


func test_knocked_down_counts_down_and_shows_in_the_flags() -> void:
	var e := StatusEffects.new()
	assert_false(e.is_down())
	e.knock_down(1.0)
	e.knock_down(0.5)
	assert_almost_eq(e.down_left, 1.0, 0.001, "the longer one stays")
	assert_eq(e.flags() & StatusEffects.DOWN, StatusEffects.DOWN, "DOWN in the flags")
	assert_eq(e.flags() & StatusEffects.TINT, 0, "but no tint")
	e.step(0.6)
	assert_true(e.is_down())
	assert_true(e.describe().contains("knocked down"))
	e.step(0.5)
	assert_false(e.is_down(), "up again")
	e.knock_down(2.0)
	e.clear()
	assert_false(e.is_down(), "cleared")

extends GutTest

var def := DragonDef.new()


func test_mouth_is_in_front_and_low() -> void:
	var m := FeedRules.mouth(def, Vector3(10, 5, 10), 0.0)
	assert_lt(m.z, 10.0 - def.body_length, "in front (-Z) of the body")
	assert_almost_eq(m.x, 10.0, 0.001)
	assert_lt(m.y, 5.0 + def.leg_length, "lowered below the chest")
	var turned := FeedRules.mouth(def, Vector3.ZERO, PI * 0.5)
	assert_lt(turned.x, -def.body_length, "facing -X after a quarter turn left")


func test_drinking_needs_water_close_below() -> void:
	assert_true(FeedRules.can_drink(Vector3(0, 1.0, 0), 0.5), "standing at the shore")
	assert_true(FeedRules.can_drink(Vector3(0, -1.0, 0), 4.0), "swimming")
	assert_false(FeedRules.can_drink(Vector3(0, 1.0, 0), 0.0), "dry land under the mouth")
	assert_false(FeedRules.can_drink(Vector3(0, 6.0, 0), 3.0), "too high above the water (a cliff, or flying)")


func test_food_reach() -> void:
	assert_true(FeedRules.food_in_reach(Vector3.ZERO, Vector3(0, -0.4, 2.0)))
	assert_false(FeedRules.food_in_reach(Vector3.ZERO, Vector3(0, 0, 5.0)))
	assert_true(FeedRules.food_in_reach(Vector3.ZERO, Vector3(0, 0, 3.2), FeedRules.REACH_SLACK))


func test_food_defs_load() -> void:
	var ids := FoodDef.all_ids()
	assert_true("meat" in ids, "meat exists: %s" % [ids])
	var meat := FoodDef.load_by_id(&"meat")
	assert_not_null(meat)
	assert_gt(meat.food, 0.0)
	assert_null(FoodDef.load_by_id(&"rocks"))


func test_food_item_dict_round_trip() -> void:
	var item := FoodItem.new(3, FoodDef.load_by_id(&"meat"), Vector3(1, 2, 3), 0.5)
	var copy := FoodItem.from_dict(item.to_dict())
	assert_not_null(copy)
	assert_eq(copy.def.id, &"meat")
	assert_eq(copy.position, Vector3(1, 2, 3))
	assert_almost_eq(copy.left, 0.5, 0.001)
	assert_null(FoodItem.from_dict({"kind": "food", "food": "rocks", "position": [0, 0, 0]}))
	assert_null(FoodItem.from_dict({"kind": "tree"}))


func _food(food: float, water: float) -> FoodDef:
	var f := FoodDef.new()
	f.food = food
	f.water = water
	return f


func test_own_species_food_fills_the_ability_bar() -> void:
	var fire := DragonDef.load_by_id(&"fire")
	var v := Vitals.new(fire)
	v.energy.value = 10.0
	v.food.value = 50.0
	var lizard := FoodDef.load_by_id(&"lizard_meat")
	var per := fire.energy_per_portion(&"lizard_meat")
	assert_gt(per, 0.0, "fire dragons recharge on lizard meat")
	FeedRules.take_in(v, lizard, per, 0.25)
	assert_almost_eq(v.energy.value, 10.0 + per * 0.25, 0.001, "energy per portion eaten")
	assert_almost_eq(v.food.value, 50.0 + lizard.food * 0.25, 0.001, "and food as usual")
	# Another species gets only the food.
	var water := DragonDef.load_by_id(&"water")
	assert_eq(water.energy_per_portion(&"lizard_meat"), 0.0)
	var w := Vitals.new(water)
	w.energy.value = 10.0
	FeedRules.take_in(w, lizard, water.energy_per_portion(&"lizard_meat"), 1.0)
	assert_eq(w.energy.value, 10.0, "no energy for a water dragon")
	assert_eq(fire.energy_per_portion(&"meat"), 0.0, "plain meat recharges nobody")


func test_eating_speed_counts_energy() -> void:
	var meat := _food(40.0, 5.0)
	assert_almost_eq(FeedRules.portions_per_tick(meat, 0.0, 25.0, 1.0), 25.0 / 40.0, 0.0001, "limited by food")
	assert_almost_eq(FeedRules.portions_per_tick(meat, 120.0, 25.0, 1.0), 25.0 / 120.0, 0.0001, "rich in energy: slower")
	var rock := _food(0.0, 0.0)
	assert_almost_eq(FeedRules.portions_per_tick(rock, 18.0, 25.0, 1.0), 25.0 / 18.0, 0.0001, "energy only (crystal)")
	assert_almost_eq(FeedRules.portions_per_tick(rock, 0.0, 25.0, 0.1), 2.5, 0.0001, "never divides by zero")


func test_eating_speed_counts_only_what_there_is_room_for() -> void:
	var fire := DragonDef.load_by_id(&"fire")
	var lizard := FoodDef.load_by_id(&"lizard_meat")
	var per := fire.energy_per_portion(&"lizard_meat")
	var v := Vitals.new(fire)
	v.food.value = 10.0
	v.water.value = 10.0
	v.energy.value = 10.0
	assert_almost_eq(FeedRules.portions_per_tick_for(v, lizard, per, 25.0, 1.0), 25.0 / per, 0.0001, "room in the ability bar: at the energy's pace")
	v.energy.fill()
	assert_almost_eq(FeedRules.portions_per_tick_for(v, lizard, per, 25.0, 1.0), 25.0 / lizard.food, 0.0001, "ability bar full: as fast as plain meat")
	v.food.fill()
	assert_almost_eq(FeedRules.portions_per_tick_for(v, lizard, per, 25.0, 1.0), 25.0 / lizard.water, 0.0001, "only thirsty: at the water's pace")
	v.water.fill()
	assert_almost_eq(FeedRules.portions_per_tick_for(v, lizard, per, 25.0, 0.1), 2.5, 0.0001, "never divides by zero")
	# A hatchling (ability bar full, cannot use it) eats its mother's half
	# portion in under 4 s.
	var hatchling := GrowthRules.grown_def(fire, GrowthRules.by_id(&"hatchling"))
	var hv := Vitals.new(hatchling)
	hv.food.value = 2.0
	var seconds := 0.5 / FeedRules.portions_per_tick_for(hv, lizard, per, hatchling.eat_rate, 1.0)
	assert_lt(seconds, 4.0, "a hatchling's share takes %.1f s" % seconds)


func test_wants_while_any_bar_has_room() -> void:
	var def := DragonDef.load_by_id(&"earth")
	var v := Vitals.new(def)
	v.food.fill()
	v.water.fill()
	v.energy.value = 20.0
	var crystal := FoodDef.load_by_id(&"crystal")
	var meat := _food(40.0, 5.0)
	assert_false(FeedRules.wants(v, meat, 0.0), "full and it gives no energy")
	assert_true(FeedRules.wants(v, meat, 25.0), "full, but its energy is wanted")
	assert_true(FeedRules.wants(v, crystal, def.energy_per_portion(&"crystal")), "earth eats crystal for energy")
	assert_false(FeedRules.wants(v, crystal, 0.0), "others leave crystal alone")
	v.energy.fill()
	assert_false(FeedRules.wants(v, meat, 25.0), "everything full")


func test_every_species_has_recharge_food_at_home() -> void:
	for id in ["fire", "water", "ice", "earth"]:
		var def := DragonDef.load_by_id(StringName(id))
		assert_eq(def.energy_foods.size(), 2, "%s: an animal and a plant" % id)
		var plant_found := false
		var animal_found := false
		for food_id: Variant in def.energy_foods:
			assert_not_null(FoodDef.load_by_id(StringName(food_id)), "%s: food %s exists" % [id, food_id])
			for fauna: FaunaDef in ContentRegistry.all_raw("fauna"):
				if fauna.meat_food == StringName(food_id):
					animal_found = animal_found or def.home_biomes.any(func(b: StringName) -> bool: return fauna.habitats.has(b))
			for flora: FloraDef in ContentRegistry.all_raw("flora"):
				if flora.food == StringName(food_id):
					for biome: BiomeDef in ContentRegistry.all_raw("biomes"):
						if def.home_biomes.has(biome.id) and biome.flora.has(flora.id):
							plant_found = true
		assert_true(animal_found, "%s: its animal lives where it does" % id)
		assert_true(plant_found, "%s: its plant grows where it does" % id)


func _dragon_corpse(type: StringName) -> FoodItem:
	var item := FoodItem.new(5, FoodDef.load_by_id(&"dragon_meat"), Vector3(4, 5, 6))
	item.dragon_type = type
	item.yaw = 1.25
	item.portions = DragonDef.load_by_id(type).corpse_meat / item.def.food
	return item


func test_same_type_corpse_gives_energy() -> void:
	var fire := DragonDef.load_by_id(&"fire")
	var water := DragonDef.load_by_id(&"water")
	assert_not_null(FoodDef.load_by_id(&"dragon_meat"), "dragon_meat exists")
	var fire_corpse := _dragon_corpse(&"fire")
	assert_true(fire_corpse.is_corpse())
	assert_eq(fire.energy_for_item(fire_corpse), fire.same_type_energy, "own species: same_type_energy")
	assert_almost_eq(fire.same_type_energy, 60.0, 0.001)
	assert_eq(water.energy_for_item(fire_corpse), 0.0, "another species: food only")
	var lizard := FoodItem.new(1, FoodDef.load_by_id(&"lizard_meat"))
	assert_eq(fire.energy_for_item(lizard), fire.energy_per_portion(&"lizard_meat"), "other food as before")
	assert_false(lizard.is_corpse())
	assert_gt(fire_corpse.total_food(), 200.0, "a dragon is a lot of meat")
	assert_false(CombatRules.can_carry(DragonDef.load_by_id(&"earth"), fire_corpse.mass()), "too heavy to carry")
	assert_gt(fire_corpse.reach_extra(), 0.5, "reached from its whole body")


func test_dragon_corpse_dict_and_record_round_trip() -> void:
	var item := _dragon_corpse(&"ice")
	item.left = 0.4
	var d := item.to_dict()
	assert_eq(d.get("dragon"), "ice")
	var copy := FoodItem.from_dict(d)
	assert_eq(copy.dragon_type, &"ice")
	assert_almost_eq(copy.yaw, 1.25, 0.001)
	assert_almost_eq(copy.left, 0.4, 0.001)
	var rec := FoodItem.from_record(item.to_record())
	assert_eq(rec.dragon_type, &"ice")
	assert_almost_eq(rec.yaw, 1.25, 0.001)
	# Older saves and plain food have no "dragon" or "yaw" key.
	var plain := FoodItem.new(1, FoodDef.load_by_id(&"meat")).to_dict()
	assert_false(plain.has("dragon") or plain.has("yaw"), "optional keys left out")
	var old := FoodItem.from_dict(plain)
	assert_eq(old.dragon_type, &"")
	assert_true(is_nan(old.yaw))
	d["dragon"] = "unicorn"
	assert_eq(FoodItem.from_dict(d).dragon_type, &"", "an unknown species is dropped")

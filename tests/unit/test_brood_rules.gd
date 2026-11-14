extends GutTest
## BroodRules: laying (clutches, waits, who may), an egg's warmth, the
## young's hunger and food. See docs/design/nesting.md, "Eggs, incubation
## and young".

var _adult: GrowthStageDef
var _hatchling: GrowthStageDef
var _fire: DragonDef
var _ice: DragonDef


func before_each() -> void:
	_adult = GrowthRules.by_id(&"adult")
	_hatchling = GrowthRules.by_id(&"hatchling")
	_fire = DragonDef.load_by_id(&"fire")
	_ice = DragonDef.load_by_id(&"ice")


func _why(n: BuiltNest, day: float, stage: GrowthStageDef = _adult, mate: bool = true, food: float = 1.0, ground: bool = true) -> String:
	return BroodRules.lay_refusal(stage, false, ground, food, mate, n, day)


func test_who_may_lay() -> void:
	var n := BuiltNest.new()
	assert_eq(_why(n, 10.0), "", "an adult with a mate, fed, on the ground")
	assert_string_contains(_why(n, 10.0, _hatchling), "adults")
	assert_string_contains(_why(n, 10.0, _adult, false), "mate")
	assert_string_contains(_why(n, 10.0, _adult, true, BroodRules.LAY_FOOD - 0.01), "hungry")
	assert_string_contains(_why(n, 10.0, _adult, true, 1.0, false), "Land")
	assert_string_contains(BroodRules.lay_refusal(_adult, true, true, 1.0, true, n, 10.0), "dead")


func test_a_clutch_of_two_then_a_wait() -> void:
	var n := BuiltNest.new()
	BroodRules.count_egg(n, 10.0)
	assert_eq(n.clutch_laid, 1)
	assert_eq(n.clutch_day, 10.0)
	assert_true(BroodRules.clutch_open(n, 10.2))
	assert_eq(_why(n, 10.2), "", "a second egg in the same clutch")
	BroodRules.count_egg(n, 10.2)
	assert_eq(n.clutch_laid, 2)
	assert_eq(n.clutch_day, 10.0, "the clutch still began on day 10")
	assert_false(BroodRules.clutch_open(n, 10.3), "full")
	assert_string_contains(_why(n, 11.0), "13.0", "the next clutch is three days on")
	assert_eq(_why(n, 13.0), "", "then a new clutch")
	BroodRules.count_egg(n, 13.0)
	assert_eq(n.clutch_laid, 1)
	assert_eq(n.clutch_day, 13.0)


func test_one_egg_then_the_window_closes() -> void:
	var n := BuiltNest.new()
	BroodRules.count_egg(n, 10.0)
	assert_false(BroodRules.clutch_open(n, 11.5), "a day and a half later the clutch is closed")
	assert_ne(_why(n, 11.5), "", "and the next is not due yet")


func test_an_egg_cools_alone_by_species_and_nest() -> void:
	var fire_hours := BroodRules.keep_hours(_fire, 1.0)
	assert_almost_eq(fire_hours, _fire.egg_keep_hours, 0.001)
	assert_gt(BroodRules.keep_hours(_ice, 1.0), fire_hours * 2.0, "ice eggs keep longest")
	assert_lt(BroodRules.keep_hours(_fire, 0.5), fire_hours, "a poorer nest keeps them less")
	assert_gt(BroodRules.keep_hours(_fire, 1.5), fire_hours, "a full one more")
	assert_almost_eq(BroodRules.keep_hours(_fire, 0.0), BroodRules.keep_hours(_fire, BroodRules.WORTH_MIN), 0.001, "never below the floor")
	var w := BroodRules.warmth_step(1.0, fire_hours * 0.5, false, _fire, 1.0)
	assert_almost_eq(w, 0.5, 0.001, "half way cold after half the time")
	assert_eq(BroodRules.warmth_step(w, fire_hours, false, _fire, 1.0), 0.0, "then cold")


func test_a_parent_warms_it_again() -> void:
	var w := BroodRules.warmth_step(0.2, BroodRules.WARM_HOURS * 0.5, true, _fire, 0.5)
	assert_almost_eq(w, 0.7, 0.001)
	assert_eq(BroodRules.warmth_step(w, BroodRules.WARM_HOURS, true, _fire, 0.5), 1.0, "no warmer than full")


func test_hunger_and_starving() -> void:
	var h := BroodRules.hunger_step(0.0, BroodRules.HUNGER_HOURS / _hatchling.hunger * 0.5, _hatchling)
	assert_almost_eq(h, 0.5, 0.001, "a hatchling is half empty in half its time")
	assert_eq(BroodRules.hunger_step(h, 100.0, _hatchling), 1.0)
	assert_eq(BroodRules.hunger_step(0.0, 10.0, GrowthRules.by_id(&"egg")), 0.0, "an egg does not hunger")
	assert_eq(BroodRules.starve_damage(10.0, 0.99, 1.0), 0.0, "not yet empty: no harm")
	assert_almost_eq(BroodRules.starve_damage(10.0, 1.0, BroodRules.STARVE_HOURS * 0.5), 5.0, 0.001)


func test_what_the_young_eat() -> void:
	for species: DragonDef in ContentRegistry.all("dragons"):
		assert_false(species.young_foods.is_empty(), "%s lists its young's food" % species.id)
		assert_true(BroodRules.eats(species, species.mother_food), "%s young eat what the mate brings" % species.id)
		for id in species.young_foods:
			assert_not_null(FoodDef.load_by_id(id), "%s young food %s exists" % [species.id, id])
	assert_true(BroodRules.eats(_fire, &"lizard_meat"))
	assert_false(BroodRules.eats(_fire, &"fish_meat"), "fire hatchlings leave fish")
	assert_false(BroodRules.eats(_fire, &"berries"))
	assert_true(_fire.egg_breath_warms, "fire eggs like heat")
	assert_false(_ice.egg_breath_warms)


func test_eggs_lie_in_the_nest_bed() -> void:
	var middle := Vector3(5.0, 2.0, -3.0)
	for i in 4:
		var p := BroodRules.egg_spot(middle, i + 1)
		assert_almost_eq(Vector2(p.x - middle.x, p.z - middle.z).length(), 0.7, 0.01)
		assert_lt(p.distance_to(middle), 1.0, "well inside the ring")
	assert_ne(BroodRules.egg_spot(middle, 1), BroodRules.egg_spot(middle, 2), "two eggs lie apart")


func test_stages_care() -> void:
	assert_true(GrowthRules.by_id(&"juvenile").follows_parent)
	assert_false(_hatchling.follows_parent)
	assert_true(GrowthRules.by_id(&"adolescent").leaves_nest)
	assert_false(GrowthRules.by_id(&"juvenile").leaves_nest)

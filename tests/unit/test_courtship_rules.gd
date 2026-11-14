extends GutTest
## CourtshipRules: who may court whom, displays giving less each time,
## gifts by worth, the nest's factor and the cap without a nest, decay.
## See docs/design/nesting.md, "Courtship with a wild dragon".

var fire: DragonDef
var earth: DragonDef
var adult: GrowthStageDef
var juvenile: GrowthStageDef


func before_each() -> void:
	fire = DragonDef.load_by_id(&"fire")
	earth = DragonDef.load_by_id(&"earth")
	adult = GrowthRules.adult(GrowthRules.stages())
	juvenile = GrowthRules.by_id(&"juvenile")


func test_only_grown_dragons_of_one_species_court() -> void:
	assert_true(CourtshipRules.can_court(fire, adult, fire, adult))
	assert_false(CourtshipRules.can_court(fire, adult, earth, adult), "another species")
	assert_false(CourtshipRules.can_court(fire, juvenile, fire, adult), "a young suitor")
	assert_false(CourtshipRules.can_court(fire, adult, fire, juvenile), "a young wild dragon")
	assert_false(CourtshipRules.can_court(null, adult, fire, adult))


func test_each_display_gives_less() -> void:
	var first := CourtshipRules.display_gain(0)
	assert_almost_eq(first, CourtshipRules.DISPLAY_GAIN, 0.0001)
	assert_lt(CourtshipRules.display_gain(1), first)
	assert_lt(CourtshipRules.display_gain(5), CourtshipRules.display_gain(4))
	var total := 0.0
	for i in 100:
		total += CourtshipRules.display_gain(i)
	assert_almost_eq(total, CourtshipRules.DISPLAY_GAIN / (1.0 - CourtshipRules.DISPLAY_FADE), 0.001, "displays alone add up to a limit")
	assert_lt(total, 1.0, "under a bare nest's factor displays alone never win it")


func test_the_nest_scales_and_caps() -> void:
	assert_almost_eq(CourtshipRules.nest_factor(false, 0.0), CourtshipRules.NO_NEST_FACTOR, 0.0001)
	assert_almost_eq(CourtshipRules.nest_factor(true, 0.5), 1.0, 0.0001, "a bare nest on a perfect place")
	assert_almost_eq(CourtshipRules.nest_factor(true, 1.0), 1.5, 0.0001, "a full one")
	assert_almost_eq(CourtshipRules.cap(false), CourtshipRules.NO_NEST_CAP, 0.0001)
	assert_almost_eq(CourtshipRules.cap(true), 1.0, 0.0001)
	var interest := 0.0
	for i in 30:
		interest = CourtshipRules.add(interest, 0.2, CourtshipRules.cap(false))
	assert_almost_eq(interest, 0.5, 0.0001, "without a nest it stops at half")
	assert_false(CourtshipRules.accepts(interest))
	assert_almost_eq(CourtshipRules.add(0.8, 0.3, CourtshipRules.cap(false)), 0.8, 0.0001, "more than the cap is not taken away")
	assert_true(CourtshipRules.accepts(CourtshipRules.add(0.9, 0.3, CourtshipRules.cap(true))))


func test_a_great_nest_wins_it_by_displays_alone() -> void:
	var interest := 0.0
	var n := 0
	while not CourtshipRules.accepts(interest) and n < 50:
		interest = CourtshipRules.add(interest, CourtshipRules.display_gain(n) * CourtshipRules.nest_factor(true, 1.0), 1.0)
		n += 1
	assert_true(CourtshipRules.accepts(interest), "after %d displays" % n)
	assert_between(n, 6, 15)


func test_gifts_by_worth() -> void:
	var horn := _part(&"horn", &"earth")
	var own_horn := _part(&"horn", &"fire")
	var scale := _part(&"scale", &"fire")
	assert_gt(CourtshipRules.gift_worth(horn, fire), CourtshipRules.gift_worth(own_horn, fire), "another species' horn is worth more than its own kind's")
	assert_gt(CourtshipRules.gift_worth(horn, fire), CourtshipRules.gift_worth(scale, fire), "than a scale of its kind")
	assert_almost_eq(CourtshipRules.gift_worth(own_horn, fire), PartDef.load_by_id(&"horn").gift_value * CourtshipRules.OWN_KIND_SHARE, 0.0001)
	var lizard := FoodItem.new(4, FoodDef.load_by_id(&"lizard_meat"))
	var boar := FoodItem.new(5, FoodDef.load_by_id(&"boar_meat"))
	assert_almost_eq(CourtshipRules.gift_worth(lizard, fire), CourtshipRules.FAVOURITE_WORTH, 0.0001, "its favourite food")
	assert_almost_eq(CourtshipRules.gift_worth(boar, fire), CourtshipRules.MEAL_WORTH, 0.0001, "any other food")
	assert_almost_eq(CourtshipRules.gift_worth(boar, earth), CourtshipRules.FAVOURITE_WORTH, 0.0001, "the earth dragon's favourite")
	lizard.left = 0.5
	assert_almost_eq(CourtshipRules.gift_worth(lizard, fire), CourtshipRules.FAVOURITE_WORTH * 0.5, 0.0001, "half eaten, half the worth")
	var stick := FoodItem.new(6)
	stick.thing = &"stick"
	assert_eq(CourtshipRules.gift_worth(stick, fire), 0.0, "a stick is nothing")
	var body := FoodItem.new(7, FoodDef.load_by_id(&"dragon_meat"))
	body.dragon_type = &"fire"
	assert_eq(CourtshipRules.gift_worth(body, fire), 0.0, "nor its own kind's body")
	body.dragon_type = &"water"
	assert_gt(CourtshipRules.gift_worth(body, fire), 0.0, "another kind's body is a meal")
	for id: StringName in [&"horn", &"claw", &"scale"]:
		assert_gt(PartDef.load_by_id(id).gift_value, 0.0, "%s has a gift value" % id)


func test_interest_falls_with_time() -> void:
	assert_almost_eq(CourtshipRules.decay(0.5, 2.0), 0.5 - 2.0 * CourtshipRules.DECAY_PER_HOUR, 0.0001)
	assert_eq(CourtshipRules.decay(0.05, 100.0), 0.0)


func _part(id: StringName, of: StringName) -> FoodItem:
	var item := FoodItem.new(3)
	item.part = id
	item.part_of = of
	return item

extends GutTest
## BloodlineRules: who a dead player lives on as, generations, the food it
## takes over, and the HUD lines. See docs/design/nesting.md, "Bloodline".


func _rec(id: int, age: float, species := "fire") -> Dictionary:
	return {"id": id, "species": species, "age": age}


func test_the_oldest_is_the_heir() -> void:
	var young: Array[Dictionary] = [_rec(3, 0.5), _rec(1, 2.5), _rec(2, 1.0)]
	assert_eq(BloodlineRules.heir_index(young, &"fire"), 1, "the oldest by age, not by place")


func test_an_egg_may_be_the_heir() -> void:
	var young: Array[Dictionary] = [_rec(1, 0.0)]
	assert_eq(BloodlineRules.heir_index(young, &"fire"), 0)


func test_equal_ages_take_the_first_laid() -> void:
	var young: Array[Dictionary] = [_rec(5, 1.0), _rec(4, 1.0)]
	assert_eq(BloodlineRules.heir_index(young, &"fire"), 1)


func test_no_heir_without_young_of_its_species() -> void:
	var none: Array[Dictionary] = []
	assert_eq(BloodlineRules.heir_index(none, &"fire"), -1)
	var other: Array[Dictionary] = [_rec(1, 1.0, "ice")]
	assert_eq(BloodlineRules.heir_index(other, &"fire"), -1)


func test_generations() -> void:
	assert_eq(BloodlineRules.next_generation(1, true), 2)
	assert_eq(BloodlineRules.next_generation(4, true), 5)
	assert_eq(BloodlineRules.next_generation(4, false), BloodlineRules.FIRST, "a new egg starts a new line")
	assert_eq(BloodlineRules.next_generation(0, true), 2, "a bad count counts as the first")


func test_food_taken_over() -> void:
	assert_eq(BloodlineRules.food_share(0.3, false), 0.7)
	assert_eq(BloodlineRules.food_share(1.5, false), 0.0)
	assert_eq(BloodlineRules.food_share(0.8, true), 1.0, "an egg is never hungry")


func test_hud_lines() -> void:
	var hatchling := GrowthRules.by_id(&"hatchling")
	var adult := GrowthRules.by_id(&"adult")
	var egg := GrowthRules.egg()
	var fire := DragonDef.load_by_id(&"fire")
	var on := "\n".join(BloodlineRules.continue_lines(hatchling, 2, true))
	assert_string_contains(on, "young hatchling")
	assert_string_contains(on, "generation 2")
	assert_string_contains(on, "mate")
	assert_false("\n".join(BloodlineRules.continue_lines(adult, 2, true)).contains("feeds"), "an adult is not fed")
	var as_egg := "\n".join(BloodlineRules.continue_lines(egg, 3, true))
	assert_string_contains(as_egg, "your egg")
	assert_false(as_egg.contains("feeds"), "nor an egg")
	var ended := "\n".join(BloodlineRules.new_line_lines(egg, fire, true, true, 3))
	assert_string_contains(ended, "no young")
	assert_string_contains(ended, "new egg in the fire dragons' nest")
	assert_string_contains(ended, "3 generations")
	assert_string_contains(ended, "given up")
	var plain := "\n".join(BloodlineRules.new_line_lines(egg, fire, true, false, 1))
	assert_eq(plain, "You start again as a new egg in the fire dragons' nest.")


func test_hud_lines_of_a_pair() -> void:
	var hatchling := GrowthRules.by_id(&"hatchling")
	var egg := GrowthRules.egg()
	var fire := DragonDef.load_by_id(&"fire")
	var fed := "\n".join(BloodlineRules.continue_lines(hatchling, 2, false, "Bob"))
	assert_string_contains(fed, "Bob still keeps the nest: it must feed you")
	assert_false(fed.contains("mate"))
	assert_string_contains("\n".join(BloodlineRules.continue_lines(egg, 2, false, "Bob")), "keep you warm")
	var left := "\n".join(BloodlineRules.new_line_lines(egg, fire, true, true, 2, "Bob"))
	assert_string_contains(left, "no young")
	assert_string_contains(left, "Your nest stays with Bob.")
	assert_false(left.contains("given up"))

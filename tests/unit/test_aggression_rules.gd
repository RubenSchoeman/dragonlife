extends GutTest
## AggressionRules: how an NPC dragon takes another dragon, by the ratio of
## their sizes and where they are. See docs/design/npc_dragons.md,
## "Aggression by size".

const S := AggressionRules.Stance


func test_size_ratio_is_other_over_self() -> void:
	var stages := GrowthRules.stages()
	var fire := DragonDef.load_by_id(&"fire")
	var adult := GrowthRules.grown_def(fire, GrowthRules.adult(stages))
	var juvenile := GrowthRules.grown_def(fire, GrowthRules.by_id(&"juvenile"))
	var adolescent := GrowthRules.grown_def(fire, GrowthRules.by_id(&"adolescent"))
	assert_almost_eq(AggressionRules.size_ratio(adult, adult), 1.0, 0.001)
	assert_true(AggressionRules.is_much_smaller(AggressionRules.size_ratio(adult, juvenile)), "a juvenile is much smaller than an adult")
	assert_true(AggressionRules.is_much_bigger(AggressionRules.size_ratio(juvenile, adult)), "an adult is much bigger than a juvenile")
	var near := AggressionRules.size_ratio(adult, adolescent)
	assert_false(AggressionRules.is_much_smaller(near) or AggressionRules.is_much_bigger(near), "an adolescent is about an adult's size (%.2f)" % near)
	assert_false(AggressionRules.is_much_bigger(AggressionRules.size_ratio(adolescent, adult)), "and an adult is not much bigger to an adolescent: it stands up to one")
	assert_true(AggressionRules.is_much_bigger(AggressionRules.size_ratio(juvenile, adolescent)), "an adolescent is much bigger to a juvenile")


func test_inside_the_territory() -> void:
	assert_eq(AggressionRules.stance(0.5, true, 100.0, false), S.ATTACK, "the much smaller is attacked")
	assert_eq(AggressionRules.stance(1.0, true, 100.0, false), S.WARN, "an equal is warned")
	assert_eq(AggressionRules.stance(2.0, true, 100.0, false), S.FLEE, "the much bigger is fled from")


func test_elsewhere() -> void:
	assert_eq(AggressionRules.stance(0.5, false, 100.0, false), S.IGNORE)
	assert_eq(AggressionRules.stance(1.0, false, 100.0, false), S.IGNORE)
	assert_eq(AggressionRules.stance(2.0, false, 100.0, false), S.IGNORE, "a big one far off is no matter")
	assert_eq(AggressionRules.stance(2.0, false, AggressionRules.NEAR - 1.0, false), S.FLEE, "a big one near is")
	assert_eq(AggressionRules.stance(0.5, false, AggressionRules.NEAR - 1.0, false), S.ATTACK, "near counts as inside")
	assert_eq(AggressionRules.stance(1.0, false, AggressionRules.NEAR - 1.0, false), S.WARN)


func test_hit_it_fights_back_unless_the_other_is_much_bigger() -> void:
	assert_eq(AggressionRules.stance(1.0, true, 10.0, true), S.ATTACK, "no warning for one that struck")
	assert_eq(AggressionRules.stance(1.0, false, 100.0, true), S.ATTACK, "outside the territory too")
	assert_eq(AggressionRules.stance(0.5, false, 100.0, true), S.ATTACK)
	assert_eq(AggressionRules.stance(1.5, false, 100.0, true), S.FLEE)


func test_badly_hurt_it_flees() -> void:
	assert_eq(AggressionRules.stance(1.0, true, 10.0, true, 0.25, 0.3), S.FLEE)
	assert_eq(AggressionRules.stance(0.5, true, 10.0, false, 0.25, 0.3), S.FLEE, "from a small one too")
	assert_eq(AggressionRules.stance(1.0, true, 10.0, true, 0.35, 0.3), S.ATTACK)
	assert_eq(AggressionRules.stance(1.0, false, 100.0, false, 0.1, 0.3), S.IGNORE, "nobody to flee from")


func test_rank_and_chase() -> void:
	assert_gt(AggressionRules.rank(S.FLEE), AggressionRules.rank(S.ATTACK))
	assert_gt(AggressionRules.rank(S.ATTACK), AggressionRules.rank(S.WARN))
	assert_eq(AggressionRules.rank(S.IGNORE), 0)
	assert_false(AggressionRules.chase_over(500.0, 384.0))
	assert_true(AggressionRules.chase_over(600.0, 384.0), "a chase ends 1.5 radii from the lair")


func test_a_mother_guards_her_nest_against_any_dragon() -> void:
	assert_true(AggressionRules.guards_against(30.0, 30.0, true, false), "a dragon near the nest with young in it")
	assert_false(AggressionRules.guards_against(30.0, 30.0, false, false), "no young: no fight")
	assert_false(AggressionRules.guards_against(50.0, 45.0, true, false), "beyond the guard range")
	assert_true(AggressionRules.guards_against(50.0, 10.0, true, false, true), "the one she fights is followed further")
	assert_false(AggressionRules.guards_against(90.0, 10.0, true, false, true), "but not for ever")
	assert_true(AggressionRules.guards_against(300.0, 20.0, false, true), "one that hurt her, anywhere, young or not")
	assert_false(AggressionRules.guards_against(300.0, 250.0, false, true), "unless it is out of her sight")

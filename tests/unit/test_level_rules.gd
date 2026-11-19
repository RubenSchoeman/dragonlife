extends GutTest
## LevelRules and Experience (docs/design/levelling.md).


func _def() -> LevellingDef:
	var d := LevellingDef.new()
	d.level_base = 60.0
	d.level_power = 1.5
	d.max_level = 5
	d.points_per_level = 1
	return d


func test_curve() -> void:
	var d := _def()
	assert_eq(LevelRules.xp_for_level(1, d), 0.0)
	assert_almost_eq(LevelRules.xp_for_level(2, d), 60.0, 0.001)
	assert_almost_eq(LevelRules.xp_for_level(3, d), 60.0 * pow(2.0, 1.5), 0.001)
	for level in range(2, 6):
		assert_gt(LevelRules.xp_for_level(level + 1, d) - LevelRules.xp_for_level(level, d),
				LevelRules.xp_for_level(level, d) - LevelRules.xp_for_level(level - 1, d), "each level costs more than the last")


func test_levels_and_progress() -> void:
	var d := _def()
	assert_eq(LevelRules.level_for(0.0, d), 1)
	assert_eq(LevelRules.level_for(59.9, d), 1)
	assert_eq(LevelRules.level_for(60.0, d), 2)
	assert_almost_eq(LevelRules.progress(30.0, d), 0.5, 0.001)
	assert_eq(LevelRules.points(0.0, d), 0)
	assert_eq(LevelRules.points(60.0, d), 1)
	d.points_per_level = 2
	assert_eq(LevelRules.points(LevelRules.xp_for_level(3, d), d), 4)


func test_max_level() -> void:
	var d := _def()
	assert_eq(LevelRules.level_for(1000000.0, d), 5)
	assert_eq(LevelRules.progress(1000000.0, d), 1.0)
	assert_eq(LevelRules.points(1000000.0, d), 4)


func test_sources() -> void:
	var d := _def()
	assert_almost_eq(LevelRules.food_xp(40.0, d), 10.0, 0.001, "0.25 per food point")
	assert_eq(LevelRules.food_xp(-5.0, d), 0.0)
	assert_almost_eq(LevelRules.kill_xp(80.0, d), 40.0, 0.001, "a deer")
	assert_eq(LevelRules.kill_xp(0.5, d), d.xp_min_kill, "a tiny animal still gives the least")
	assert_eq(LevelRules.kill_xp(350.0, d), d.xp_max_kill, "a horse: capped, not a whole level")
	assert_almost_eq(LevelRules.dragon_kill_xp(0.5, d), d.xp_dragon_kill * 0.5, 0.001, "a juvenile is worth half an adult")
	assert_almost_eq(LevelRules.days_xp(3, d), 3.0 * d.xp_per_day, 0.001)


func test_human_kill_xp() -> void:
	var d := _def()
	d.xp_human_factor = 1.5
	var deer := FaunaDef.new()
	deer.mass = 80.0
	var man := HumanDef.new()
	man.mass = 80.0
	assert_almost_eq(LevelRules.creature_kill_xp(deer, false, d), LevelRules.kill_xp(80.0, d), 0.001, "an animal: the plain mass rule")
	assert_almost_eq(LevelRules.creature_kill_xp(man, false, d), LevelRules.kill_xp(80.0, d) * 1.5, 0.001, "a human gives more")
	assert_almost_eq(LevelRules.creature_kill_xp(man, true, d), LevelRules.kill_xp(80.0, d) * 1.5 * d.hunt_xp_factor, 0.001, "hunted too")
	var footman := HumanDef.by_id(&"footman")
	assert_not_null(footman)
	assert_lt(LevelRules.creature_kill_xp(footman, false), LevelRules.xp_for_level(2), "one footman is not a whole level")
	man.xp_factor = 2.0
	assert_almost_eq(LevelRules.creature_kill_xp(man, false, d), LevelRules.kill_xp(80.0, d) * 1.5 * 2.0, 0.001, "its own xp_factor on top")
	var knight := HumanDef.by_id(&"knight")
	var kxp := LevelRules.creature_kill_xp(knight, false)
	assert_gt(kxp, 1.8 * LevelRules.creature_kill_xp(footman, false), "a knight is worth about two footmen")
	assert_almost_eq(kxp, 100.0, 0.5, "a knight: 100 XP")


func test_days_crossed() -> void:
	assert_eq(LevelRules.days_crossed(0.9, 1.1), 1)
	assert_eq(LevelRules.days_crossed(1.1, 1.9), 0)
	assert_eq(LevelRules.days_crossed(0.5, 3.2), 3)
	assert_eq(LevelRules.days_crossed(5.0, 2.0), 0, "getting younger gives nothing")


func test_heir_share() -> void:
	var d := _def()
	d.heir_share = 0.25
	assert_almost_eq(LevelRules.heir_xp(400.0, d), 100.0, 0.001)
	d.heir_share = 3.0
	assert_almost_eq(LevelRules.heir_xp(400.0, d), 400.0, 0.001, "never more than the parent had")


func test_content_def() -> void:
	var d := LevelRules.def()
	assert_not_null(d)
	assert_eq(d.id, &"default")
	assert_gt(d.max_level, 1)
	# A young dragon of the first guesses reaches a few levels by adulthood
	# from days alone, not the last level.
	var adult_days := 9
	var level := LevelRules.level_for(LevelRules.days_xp(adult_days, d), d)
	assert_between(level, 2, d.max_level - 1)


func test_experience_round_trip() -> void:
	var e := Experience.new()
	e.xp = 123.4567
	e.upgrades = {"tough_hide": 2}
	var back := Experience.new()
	back.from_dict(e.to_dict())
	assert_almost_eq(back.xp, 123.457, 0.001)
	assert_eq(back.upgrades, {"tough_hide": 2})
	back.from_dict({"xp": -5, "upgrades": "bad"})
	assert_eq(back.xp, 0.0)
	assert_eq(back.upgrades, {})
	e.clear()
	assert_eq(e.xp, 0.0)
	assert_eq(e.upgrades, {})


func test_human_player_kill_xp() -> void:
	var footman := HumanDef.by_id(&"footman")
	assert_almost_eq(LevelRules.human_player_kill_xp(footman), LevelRules.creature_kill_xp(footman, false), 0.0001, "as a footman's")
	assert_gt(LevelRules.human_player_kill_xp(footman), LevelRules.kill_xp(footman.mass), "more than an animal of its weight")
	assert_almost_eq(LevelRules.human_player_kill_xp(null), LevelRules.def().xp_min_kill, 0.0001)

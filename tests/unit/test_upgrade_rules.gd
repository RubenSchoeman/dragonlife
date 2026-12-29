extends GutTest
## UpgradeRules and UpgradeDef content (docs/design/levelling.md).


func _up(id: String, group: StringName, per_rank: float, max_rank: int = 5, cost: int = 1, min_level: int = 1) -> UpgradeDef:
	var u := UpgradeDef.new()
	u.id = StringName(id)
	u.display_name = id
	u.max_rank = max_rank
	u.cost = cost
	u.min_level = min_level
	u.set(group, per_rank)
	return u


func _list() -> Array[UpgradeDef]:
	var out: Array[UpgradeDef] = [_up("hide", &"health", 0.1), _up("claws", &"strength", 0.1, 3, 2),
			_up("fire", &"ability", 0.1, 5, 1, 4), _up("lean", &"hunger", -0.06)]
	return out


func test_factors_add_up_per_group() -> void:
	var f := UpgradeRules.factors({"hide": 2, "lean": 5}, _list())
	assert_almost_eq(f[&"health"], 1.2, 0.0001)
	assert_almost_eq(f[&"hunger"], 0.7, 0.0001)
	assert_eq(f[&"stamina"], 1.0)
	f = UpgradeRules.factors({"claws": 6}, _list())
	var g := 1.0 / (1.0 + LevelRules.def().tier_falloff)
	assert_almost_eq(f[&"strength"], 1.0 + 0.1 * (3.0 + 3.0 * g), 0.0001, "ranks of the second tier count less")
	var cap := UpgradeRules.rank_cap(_list()[1])
	assert_eq(UpgradeRules.factors({"claws": cap + 50}, _list()), UpgradeRules.factors({"claws": cap}, _list()), "ranks over the cap do not count")
	var list := _list()
	list.append(_up("starve", &"hunger", -0.5))
	assert_eq(UpgradeRules.factors({"starve": 5}, list)[&"hunger"], UpgradeRules.MIN_FACTOR, "never below the floor")


func test_apply_scales_the_grown_def() -> void:
	var grown := DragonDef.new()
	var same := UpgradeRules.apply(grown, {}, _list())
	assert_eq(same, grown, "no ranks: the same def")
	var d := UpgradeRules.apply(grown, {"hide": 1, "claws": 2, "lean": 1}, _list())
	assert_ne(d, grown, "a copy")
	assert_almost_eq(d.max_health, grown.max_health * 1.1, 0.001)
	assert_almost_eq(d.health_regen, grown.health_regen * 1.1, 0.001)
	assert_almost_eq(d.bite_damage, grown.bite_damage * 1.2, 0.001)
	assert_almost_eq(d.claw_damage, grown.claw_damage * 1.2, 0.001)
	assert_eq(d.carry_capacity, grown.carry_capacity, "strength is not carrying")
	assert_almost_eq(d.food_drain, grown.food_drain * 0.94, 0.0001)
	assert_almost_eq(d.water_drain, grown.water_drain * 0.94, 0.0001)
	assert_eq(d.max_stamina, grown.max_stamina)
	assert_eq(d.walk_speed, grown.walk_speed, "speeds are not changed")


func test_apply_on_top_of_growth() -> void:
	var species := DragonDef.new()
	var stage := GrowthStageDef.new()
	stage.health = 0.5
	var d := UpgradeRules.apply(GrowthRules.grown_def(species, stage), {"hide": 3}, _list())
	assert_almost_eq(d.max_health, species.max_health * 0.5 * 1.3, 0.001)


func test_ability() -> void:
	var a := AbilityDef.new()
	a.damage = 10.0
	a.damage_per_second = 20.0
	a.effect_strength = 1.0
	a.reach = 30.0
	assert_null(UpgradeRules.apply_ability(null, {"fire": 1}, _list()))
	assert_eq(UpgradeRules.apply_ability(a, {"hide": 2}, _list()), a, "other upgrades leave it alone")
	var b := UpgradeRules.apply_ability(a, {"fire": 2}, _list())
	assert_almost_eq(b.damage, 12.0, 0.001)
	assert_almost_eq(b.damage_per_second, 24.0, 0.001)
	assert_almost_eq(b.effect_strength, 1.2, 0.001)
	assert_eq(b.reach, 30.0, "reach is not changed")
	assert_eq(a.damage, 10.0, "the original is untouched")


func test_points() -> void:
	var list := _list()
	var level3 := LevelRules.xp_for_level(3)
	assert_eq(UpgradeRules.spent({"hide": 2, "claws": 1}, list), 4)
	assert_eq(UpgradeRules.points_left(level3, {}, list), LevelRules.points(level3))
	assert_eq(UpgradeRules.points_left(level3, {"hide": 5}, list), 0, "never below 0")


func test_refusal_and_buying() -> void:
	var list := _list()
	var hide: UpgradeDef = list[0]
	var claws: UpgradeDef = list[1]
	var fire: UpgradeDef = list[2]
	assert_ne(UpgradeRules.refusal(hide, 0.0, {}, true, list), "", "no points at level 1")
	var xp := LevelRules.xp_for_level(4)  # 3 points
	assert_eq(UpgradeRules.refusal(hide, xp, {}, true, list), "")
	var ranks := UpgradeRules.bought(hide, {})
	assert_eq(ranks, {"hide": 1})
	ranks = UpgradeRules.bought(claws, ranks)
	assert_eq(ranks["claws"], 1)
	assert_string_contains(UpgradeRules.refusal(claws, xp, ranks, true, list), "costs 2")
	assert_eq(UpgradeRules.refusal(hide, xp, {"hide": UpgradeRules.rank_cap(hide)}, true, list).contains("last rank"), true)
	assert_false(UpgradeRules.refusal(hide, xp, {"hide": 5}, true, list).contains("last rank"), "a full first tier takes more")
	assert_string_contains(UpgradeRules.refusal(fire, LevelRules.xp_for_level(3), {}, true, list), "level 4")
	assert_string_contains(UpgradeRules.refusal(fire, xp, {}, false, list), "ability")
	assert_eq(UpgradeRules.refusal(null, xp, {}, true, list), "No such upgrade")


func test_shipped_upgrades() -> void:
	var all := UpgradeRules.all()
	assert_gte(all.size(), 6, "the first set of upgrades is in content")
	for id in [&"tough_hide", &"endurance", &"strong_claws", &"digger", &"inner_fire", &"lean_body"]:
		assert_not_null(UpgradeRules.by_id(id), "upgrade %s" % id)
	for u in all:
		assert_true(u.display_name != "" and u.description != "", "%s is named and described" % u.id)
		var changes := 0
		for g in UpgradeDef.GROUPS:
			if u.per_rank(g) != 0.0 and g != &"size":
				changes += 1
		assert_eq(changes, 1, "%s changes one group (size rides along)" % u.id)
	# At their last ranks every upgrade together leaves a dragon sound.
	var ranks := {}
	for u in all:
		ranks[String(u.id)] = u.max_rank
	var f := UpgradeRules.factors(ranks, all)
	assert_gt(f[&"hunger"], 0.5, "lean body never makes a dragon need almost nothing")
	assert_lt(f[&"health"], 2.0, "tough hide stays under double health")


func test_experience_round_trip_keeps_ranks() -> void:
	var e := Experience.new()
	e.xp = 100.0
	e.upgrades = {"tough_hide": 2}
	var back := Experience.new()
	back.from_dict(e.to_dict())
	assert_eq(back.upgrades, {"tough_hide": 2})


func test_blocked_leaves_points_out() -> void:
	var list := _list()
	var hide: UpgradeDef = list[0]
	var fire: UpgradeDef = list[2]
	assert_eq(UpgradeRules.blocked(hide, 0.0, {}, true), "", "short of points is not a block")
	assert_string_contains(UpgradeRules.refusal(hide, 0.0, {}, true, list), "costs")
	assert_string_contains(UpgradeRules.blocked(hide, 0.0, {"hide": UpgradeRules.rank_cap(hide)}, true), "last rank")
	assert_string_contains(UpgradeRules.blocked(fire, 0.0, {}, true), "level 4")


func test_preview_now_and_next() -> void:
	var list := _list()
	var species := DragonDef.new()
	var stage := GrowthRules.adult()
	assert_eq(UpgradeRules.group_of(list[0]), &"health")
	var p := UpgradeRules.preview(list[0], species, stage, {"hide": 1}, list)
	assert_eq(p[0], "Health")
	assert_almost_eq(float(p[1]), species.max_health * 1.1, 0.001)
	assert_almost_eq(float(p[2]), species.max_health * 1.2, 0.001)
	p = UpgradeRules.preview(list[0], species, stage, {"hide": 5}, list)
	assert_gt(float(p[2]), float(p[1]), "past the first tier next is still more")
	p = UpgradeRules.preview(list[0], species, stage, {"hide": UpgradeRules.rank_cap(list[0])}, list)
	assert_eq(p[1], p[2], "at the last rank next is now")
	p = UpgradeRules.preview(list[3], species, stage, {}, list)
	assert_almost_eq(float(p[2]), float(p[1]) * 0.94, 0.0001, "lean: less food a minute")


func test_key_name() -> void:
	InputDefaults.apply()
	assert_eq(InputDefaults.key_name("upgrades"), "U")


func test_strong_wings_raise_the_climb_speed() -> void:
	var wings := UpgradeRules.by_id(&"strong_wings")
	assert_not_null(wings, "content has a climb upgrade")
	assert_eq(UpgradeRules.group_of(wings), &"climb")
	var grown := DragonDef.new()
	var d := UpgradeRules.apply(grown, {"strong_wings": 2})
	assert_almost_eq(d.flap_climb, grown.flap_climb * (1.0 + 2.0 * wings.climb), 0.0001)
	assert_eq(d.flap_cruise_speed, grown.flap_cruise_speed, "only the climb")
	assert_eq(UpgradeRules.shown(&"climb", d, null)[1], d.flap_climb)


func test_keen_senses_lengthen_and_widen_the_hunt_sense() -> void:
	var keen := UpgradeRules.by_id(&"keen_senses")
	assert_not_null(keen, "content has a hunt sense upgrade")
	assert_eq(UpgradeRules.group_of(keen), &"senses")
	var grown := DragonDef.new()
	var d := UpgradeRules.apply(grown, {"keen_senses": keen.max_rank})
	assert_almost_eq(d.hunt_seconds, grown.hunt_seconds * (1.0 + keen.max_rank * keen.senses), 0.0001)
	assert_almost_eq(d.hunt_range, grown.hunt_range * (1.0 + keen.max_rank * keen.senses), 0.0001)
	assert_eq(d.hunt_cooldown, grown.hunt_cooldown, "the rest stays the same")
	assert_eq(UpgradeRules.shown(&"senses", d, null), ["Hunt sense reach (m)", d.hunt_range])


func test_sleek_wings_lower_the_zoom_climb_drag() -> void:
	var sleek := UpgradeRules.by_id(&"sleek_wings")
	assert_not_null(sleek, "content has a zoom climb upgrade")
	assert_eq(UpgradeRules.group_of(sleek), &"zoom")
	var grown := DragonDef.new()
	var d := UpgradeRules.apply(grown, {"sleek_wings": 5})
	assert_almost_eq(d.zoom_drag, grown.zoom_drag * (1.0 + 5.0 * sleek.zoom), 0.0001)
	assert_gt(d.zoom_drag, 0.0, "never no drag at all")
	assert_eq(d.glide_speed, grown.glide_speed, "only the zoom drag")


func test_tiers_and_pips() -> void:
	var hide := _up("hide", &"health", 0.1)
	var d := LevellingDef.new()
	d.upgrade_tiers = 20
	d.tier_falloff = 1.0
	assert_eq(UpgradeRules.rank_cap(hide, d), 100)
	assert_almost_eq(UpgradeRules.weight(hide, 5, d), 5.0, 0.0001)
	assert_almost_eq(UpgradeRules.weight(hide, 7, d), 6.0, 0.0001, "two ranks of tier 2 at half")
	assert_almost_eq(UpgradeRules.weight(hide, 15, d), 5.0 + 2.5 + 5.0 / 3.0, 0.0001, "tier 3 at a third")
	assert_almost_eq(UpgradeRules.weight(hide, 100, d) - UpgradeRules.weight(hide, 99, d), 1.0 / 20.0, 0.0001, "the last rank still counts")
	assert_eq(UpgradeRules.pips(hide, 0, d), [-1, -1, -1, -1, -1] as Array[int])
	assert_eq(UpgradeRules.pips(hide, 3, d), [0, 0, 0, -1, -1] as Array[int])
	assert_eq(UpgradeRules.pips(hide, 5, d), [0, 0, 0, 0, 0] as Array[int], "all green")
	assert_eq(UpgradeRules.pips(hide, 6, d), [1, 0, 0, 0, 0] as Array[int], "the first goes orange")
	assert_eq(UpgradeRules.pips(hide, 10, d), [1, 1, 1, 1, 1] as Array[int], "all orange")
	assert_eq(UpgradeRules.pips(hide, 11, d), [2, 1, 1, 1, 1] as Array[int], "then the next colour")
	assert_eq(UpgradeRules.pips(hide, 100, d), [19, 19, 19, 19, 19] as Array[int])


func test_every_point_fits_in_one_upgrade() -> void:
	var lv := LevelRules.def()
	assert_eq(lv.max_level, 100, "levels to 100")
	var points := LevelRules.points(LevelRules.xp_for_level(lv.max_level))
	for u in UpgradeRules.all():
		assert_gte(UpgradeRules.rank_cap(u) * u.cost, points, "%s can take all %d points" % [u.id, points])
	# One upgrade with every point: strong, not absurd (the floor holds the drains).
	var hide := UpgradeRules.by_id(&"tough_hide")
	var f: float = UpgradeRules.factors({"tough_hide": points})[&"health"]
	assert_between(f, 3.0, 6.0, "99 points of tough hide: health × %.2f" % f)


func test_size_grows_the_body() -> void:
	var grown := DragonDef.new()
	var hide := _up("hide", &"health", 0.1)
	hide.size = 0.03
	var list: Array[UpgradeDef] = [hide]
	var d := UpgradeRules.apply(grown, {"hide": 5}, list)
	assert_almost_eq(d.model_scale, grown.model_scale * 1.15, 0.0001, "five ranks: 15 % bigger")
	assert_almost_eq(d.body_length, grown.body_length * 1.15, 0.0001)
	assert_almost_eq(d.wing_length, grown.wing_length * 1.15, 0.0001)
	assert_almost_eq(d.bite_reach, grown.bite_reach * 1.15, 0.0001, "reaches grow with it")
	assert_almost_eq(d.head_length, grown.head_length * 1.15, 0.0001)
	assert_almost_eq(d.max_health, grown.max_health * 1.5, 0.001, "and the health as before")
	assert_eq(d.walk_speed, grown.walk_speed, "speeds are not changed")
	var tough := UpgradeRules.by_id(&"tough_hide")
	assert_gt(tough.size, 0.0, "Tough hide makes a dragon bigger")
	assert_eq(UpgradeRules.group_of(tough), &"health", "its row shows health")


func test_dragon_size_follows_its_upgrades() -> void:
	var d := Dragon.new(DragonDef.load_by_id(&"fire"))
	assert_almost_eq(d.size(), 1.0, 0.0001, "a plain adult")
	d.experience.upgrades = {"tough_hide": 5}
	d.regrow()
	assert_almost_eq(d.size(), 1.0 + 5.0 * UpgradeRules.by_id(&"tough_hide").size, 0.0001, "bigger with tough hide")
	d.free()


func test_every_rank_keeps_adding() -> void:
	# Owner 2026-11-24: a perk must not stop growing while points go in.
	var lv := LevelRules.def()
	for u in UpgradeRules.all():
		var g := UpgradeRules.group_of(u)
		var last := UpgradeRules.factors({String(u.id): 0})[g] as float
		for rank in range(1, UpgradeRules.rank_cap(u, lv) + 1):
			var f: float = UpgradeRules.factors({String(u.id): rank})[g]
			var step := absf(f - last) / last
			if step < 0.003:
				assert_true(false, "%s rank %d changes it only %.2f %%" % [u.id, rank, step * 100.0])
				break
			last = f
		assert_gt(last, 0.0, "%s never reaches 0" % u.id)


func test_lowering_groups_keep_falling_without_the_floor() -> void:
	var lean := _up("lean", &"hunger", -0.06)
	var list: Array[UpgradeDef] = [lean]
	assert_almost_eq(UpgradeRules.factors({"lean": 5}, list)[&"hunger"], 0.7, 0.0001, "first tier as before")
	var a: float = UpgradeRules.factors({"lean": 50}, list)[&"hunger"]
	var b: float = UpgradeRules.factors({"lean": 100}, list)[&"hunger"]
	assert_lt(b, a, "more ranks, less drain")
	assert_gt(b, UpgradeRules.MIN_FACTOR * 0.5, "but never near nothing (%.3f)" % b)


func test_heavy_tail_and_long_sweep() -> void:
	var heavy := UpgradeRules.by_id(&"heavy_tail")
	var long := UpgradeRules.by_id(&"long_sweep")
	assert_not_null(heavy, "content has a tail damage upgrade")
	assert_not_null(long, "content has a tail reach upgrade")
	assert_eq(UpgradeRules.group_of(heavy), &"tail")
	assert_eq(UpgradeRules.group_of(long), &"sweep")
	var grown := DragonDef.new()
	var d := UpgradeRules.apply(grown, {"heavy_tail": 2, "long_sweep": 3})
	assert_almost_eq(d.tail_damage, grown.tail_damage * (1.0 + 2.0 * heavy.tail), 0.0001, "harder")
	assert_almost_eq(d.tail_knock, grown.tail_knock * (1.0 + 2.0 * heavy.tail), 0.0001, "knocks further")
	assert_almost_eq(d.tail_reach, grown.tail_reach * (1.0 + 3.0 * long.sweep), 0.0001, "reaches further")
	assert_gt(TailRules.level_radius(d), TailRules.level_radius(grown), "and levels a wider disc")
	assert_eq(d.claw_damage, grown.claw_damage, "the claws are left alone")
	assert_eq(d.tail_arc, grown.tail_arc, "and the arc")
	assert_eq(UpgradeRules.shown(&"tail", d, null), ["Tail sweep damage", d.tail_damage])
	assert_eq(UpgradeRules.shown(&"sweep", d, null), ["Tail sweep reach (m)", d.tail_reach])


func test_storm_wings_and_tempest() -> void:
	var storm := UpgradeRules.by_id(&"storm_wings")
	var tempest := UpgradeRules.by_id(&"tempest")
	assert_not_null(storm, "content has a gust strength upgrade")
	assert_not_null(tempest, "content has a gust reach upgrade")
	assert_eq(UpgradeRules.group_of(storm), &"gust")
	assert_eq(UpgradeRules.group_of(tempest), &"tempest")
	var grown := DragonDef.new()
	var d := UpgradeRules.apply(grown, {"storm_wings": 2, "tempest": 3})
	assert_almost_eq(d.gust_knock, grown.gust_knock * (1.0 + 2.0 * storm.gust), 0.0001, "blows harder")
	assert_almost_eq(d.gust_down, grown.gust_down * (1.0 + 2.0 * storm.gust), 0.0001, "keeps them down longer")
	assert_almost_eq(d.gust_reach, grown.gust_reach * (1.0 + 3.0 * tempest.tempest), 0.0001, "reaches further")
	assert_eq(d.gust_arc, grown.gust_arc, "the cone is as wide")
	assert_eq(d.tail_knock, grown.tail_knock, "the tail is left alone")
	assert_eq(UpgradeRules.shown(&"gust", d, null), ["Wing gust push (m/s)", d.gust_knock])
	assert_eq(UpgradeRules.shown(&"tempest", d, null), ["Wing gust reach (m)", d.gust_reach])


func test_night_eyes() -> void:
	var eyes := UpgradeRules.by_id(&"night_eyes")
	assert_not_null(eyes, "content has a night vision upgrade")
	assert_eq(UpgradeRules.group_of(eyes), &"night")
	var grown := DragonDef.new()
	var d := UpgradeRules.apply(grown, {"night_eyes": 5})
	assert_almost_eq(d.night_seconds, grown.night_seconds * (1.0 + 5.0 * eyes.night), 0.0001, "lasts longer")
	assert_eq(d.night_range, grown.night_range, "sees as far")
	assert_eq(d.night_cooldown, grown.night_cooldown, "rests as long")
	assert_eq(d.hunt_seconds, grown.hunt_seconds, "the hunt sense is left alone")
	assert_eq(UpgradeRules.shown(&"night", d, null), ["Night vision time (s)", d.night_seconds])


func test_keen_senses_widens_targeting() -> void:
	var keen := UpgradeRules.by_id(&"keen_senses")
	var grown := DragonDef.new()
	var d := UpgradeRules.apply(grown, {"keen_senses": 5})
	assert_almost_eq(d.target_range, grown.target_range * (1.0 + 5.0 * keen.senses), 0.0001, "R targets from further")
	assert_almost_eq(d.target_range / d.hunt_range, grown.target_range / grown.hunt_range, 0.0001, "with the hunt sense")

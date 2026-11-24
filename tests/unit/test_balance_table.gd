extends GutTest
## The balance table (Phase 13 task 6) and the relations the design notes
## promised, checked on it for every species. Prints the whole table.
## See docs/design/polish.md, "Balance pass".


func test_prints_the_table() -> void:
	var text := BalanceTable.describe()
	gut.p(text)
	for section in BalanceTable.SECTIONS:
		assert_false(BalanceTable.describe(section).begins_with("No section"), section)
	assert_true(BalanceTable.describe("nonsense").begins_with("No section"))


func _species() -> Array[DragonDef]:
	var out: Array[DragonDef] = []
	for id in ContentRegistry.ids(&"dragons"):
		out.append(DragonDef.load_by_id(StringName(id)))
	return out


func test_each_stage_is_stronger_than_the_last() -> void:
	for sp in _species():
		var rows := BalanceTable.stages(sp)
		var last := {}
		for r in rows:
			if r["stage"] == &"egg":
				continue
			if not last.is_empty():
				for key in ["health", "food", "water", "run", "power"]:
					assert_gt(r[key], last[key], "%s %s: more %s than a %s" % [sp.id, r["stage"], key, last["stage"]])
			last = r
		for r in rows:
			if r["stage"] == &"juvenile":
				assert_lt(r["power_share"], 0.5, "%s: a juvenile is far below an adult (%.0f %%)" % [sp.id, r["power_share"] * 100.0])
			if r["stage"] == &"adolescent":
				assert_between(r["power_share"], 0.3, 0.8, "%s: an adolescent is between (%.0f %%)" % [sp.id, r["power_share"] * 100.0])


func test_the_mother_brings_what_her_young_eat() -> void:
	for sp in _species():
		var rows := BalanceTable.mother(sp)
		assert_gt(rows.size(), 0, "%s: she feeds some stage" % sp.id)
		for r in rows:
			var label := "%s %s" % [sp.id, r["stage"]]
			assert_gt(r["hungry_at"], r["bar"] * 0.5, "%s: she goes again while it is over half full (%.0f of %.0f)" % [label, r["hungry_at"], r["bar"]])
			assert_gt(r["left_busy"], r["trip"] * 1.5, "%s: busy all the while, it does not go empty before her worst trip is back (%.1f min against %.1f)" % [label, r["left_busy"], r["trip"]])
			assert_lt(r["leftover_minutes"], r["rot_minutes"], "%s: what it has no room for is eaten before it rots (%.1f min)" % [label, r["leftover_minutes"]])
			assert_gt(r["rest_wait"], r["trip"], "%s: at rest its hunger, not her clock, sets the pace (%.1f min between shares)" % [label, r["rest_wait"]])
			assert_gt(r["clock_per_hour"], r["used_per_hour"] * 2.0, "%s: the clock alone would bring far too much (%.0f against %.0f an hour)" % [label, r["clock_per_hour"], r["used_per_hour"]])


func test_the_first_level_comes_early() -> void:
	var hatch := GrowthRules.by_id(&"hatchling").from_day
	var deer := ContentRegistry.get_def("fauna", &"deer") as FaunaDef
	for sp in _species():
		var day := hatch
		while BalanceTable.life_xp(sp, 0.0, day, deer) < LevelRules.xp_for_level(2) and day < 9.0:
			day += 0.05
		var minutes := (day - hatch) * BalanceTable.day_seconds() / 60.0
		gut.p("%s: level 2 after %.0f real minutes" % [sp.id, minutes])
		assert_between(minutes, 5.0, 30.0, "%s: level 2 %.0f real minutes after hatching" % [sp.id, minutes])
		assert_gt(BalanceTable.life_xp(sp, 0.0, hatch, deer), 0.0, "%s: hatching itself earns some XP" % sp.id)


func test_prey_sizes() -> void:
	for sp in _species():
		for r in BalanceTable.prey(sp):
			if r["animal"] == &"deer":
				# Owner request 2026-11-24: animals fill much less (meat × 0.35), a dragon must hunt more.
				assert_between(r["adult_minutes"], 3.0, 10.0, "%s: a deer feeds an adult %.0f min" % [sp.id, r["adult_minutes"]])
			if r["health"] < 15.0:
				assert_lt(r["adult_bars"], 0.25, "%s: a %s is a snack (%.2f bars)" % [sp.id, r["animal"], r["adult_bars"]])
			assert_lt(r["kill_xp"], LevelRules.xp_for_level(2), "%s: no single kill is a level (%s %.0f XP)" % [sp.id, r["animal"], r["kill_xp"]])


func test_fights_by_stage() -> void:
	for sp in _species():
		for r in BalanceTable.fight(sp):
			var label := "%s: player %s against wild %s" % [sp.id, r["player"], r["wild"]]
			if r["player"] == r["wild"]:
				assert_almost_eq(r["power_ratio"], 1.0, 0.001, label)
				assert_gte(r["wild_hits"], 4, "%s: equals are not killed at once (%d strikes)" % [label, r["wild_hits"]])
			var p := GrowthRules.by_id(r["player"])
			var w := GrowthRules.by_id(r["wild"])
			if p.from_day > w.from_day:
				assert_gt(r["power_ratio"], 1.5, "%s: the older wins clearly (%.2f)" % [label, r["power_ratio"]])
			if p.from_day < w.from_day:
				assert_lt(r["power_ratio"], 0.67, "%s: the younger should flee (%.2f)" % [label, r["power_ratio"]])


## Phase 22 Part E: a lone archer beats a juvenile from range but must not
## stand and trade with an adult (docs/design/human_player.md).
func test_a_human_against_dragons() -> void:
	var bow := WeaponDef.by_id(&"bow")
	var bolt := WeaponDef.by_id(&"crossbow")
	assert_gte(bolt.damage, bow.damage * 2.0, "A bolt is worth two arrows at least")
	for sp in _species():
		for r in BalanceTable.humans(sp):
			var what := "%s %s" % [sp.id, r["stage"]]
			if r["stage"] == &"juvenile":
				assert_between(r["arrows"], 4, 8, "%s: arrows to kill" % what)
				assert_gte(r["strikes"], 5, "%s: strikes to kill a human" % what)
			if r["stage"] == &"adult":
				assert_gte(r["arrows"], 12, "%s: arrows to kill" % what)
				assert_gte(r["bow_seconds"], 15.0, "%s: seconds of bow fire" % what)
				assert_lte(r["strikes"], 3, "%s: strikes to kill a human" % what)
				assert_gt(r["shield_strikes"], r["strikes"], "%s: a shield holds longer" % what)
				if r["ability"] == "breath":
					assert_lte(r["ability_kill"], 10.0, "%s: seconds of breath to kill a human" % what)

extends GutTest
## The levelling numbers hang together (content check, Phase 11 task 4): a
## dragon that lives a typical young life (fed by its mother until she
## stops, then hunting deer for its food) reaches a sensible level by the
## day it is grown, a quiet one fewer but some; an adult keeps levelling at
## a sensible pace; and no upgrade makes a juvenile beat an adult.
## See docs/design/levelling.md, "Bloodline, multiplayer, balance".

## Real seconds of one in-game day at time scale 1.
var _day := WorldClock.new().day_length
## A typical mix of resting, walking and flying (VitalsActivity.DRAIN).
const TYPICAL_DRAIN := 1.3
## Steps per in-game day when summing the food a life uses.
const STEPS := 40


## Food a dragon of `species` uses from day `from` to day `to`, split into
## what the mother brings (stages she feeds) and what it hunts.
func _food_used(species: DragonDef, from: float, to: float) -> Dictionary:
	var fed := 0.0
	var hunted := 0.0
	var step := 1.0 / STEPS
	var t := from
	while t < to - 0.0001:
		var stage := GrowthRules.stage_for(t + step * 0.5)
		if not stage.is_egg:
			var def := GrowthRules.grown_def(species, stage)
			var used := def.food_drain * TYPICAL_DRAIN * step * _day
			if stage.mother_feeds:
				fed += used
			else:
				hunted += used
		t += step
	return {"fed": fed, "hunted": hunted}


## XP from day `from` to `to` for a dragon that eats what it uses and
## hunts animals of `prey` for the food the mother does not bring
## (`hunts` false: it eats things it does not kill).
func _xp(species: DragonDef, from: float, to: float, prey: FaunaDef, hunts: bool) -> float:
	var food := _food_used(species, from, to)
	var xp := LevelRules.food_xp(food["fed"] + food["hunted"])
	xp += LevelRules.days_xp(LevelRules.days_crossed(from, to))
	if hunts:
		var kills := float(food["hunted"]) / prey.meat_for(1.0)
		xp += kills * LevelRules.kill_xp(prey.mass_for(1.0))
	return xp


func _deer() -> FaunaDef:
	return ContentRegistry.get_def("fauna", &"deer") as FaunaDef


func test_levels_by_the_adult_day() -> void:
	var adult_day := GrowthRules.adult(GrowthRules.stages()).from_day
	var deer := _deer()
	assert_not_null(deer, "deer exists")
	if deer == null:
		return
	for id in ContentRegistry.ids(&"dragons"):
		var species := DragonDef.load_by_id(id)
		var hunting := _xp(species, 0.0, adult_day, deer, true)
		var quiet := _xp(species, 0.0, adult_day, deer, false)
		var level := LevelRules.level_for(hunting)
		var quiet_level := LevelRules.level_for(quiet)
		gut.p("%s: by day %.0f %.0f XP (level %d) hunting, %.0f XP (level %d) quiet" % [id, adult_day, hunting, level, quiet, quiet_level])
		assert_between(level, 4, 7, "%s: a hunting young life reaches level %d by the adult day (%.0f XP)" % [id, level, hunting])
		assert_between(quiet_level, 3, level, "%s: a quiet one reaches level %d (%.0f XP)" % [id, quiet_level, quiet])


func test_an_adult_keeps_levelling() -> void:
	var adult := GrowthRules.adult(GrowthRules.stages())
	var deer := _deer()
	if deer == null:
		return
	for id in ContentRegistry.ids(&"dragons"):
		var species := DragonDef.load_by_id(id)
		var young := _xp(species, 0.0, adult.from_day, deer, true)
		var per_day := _xp(species, adult.from_day, adult.from_day + 1.0, deer, true)
		# Days (of 20 real minutes) from the adult day to level 10 and to
		# the last level, hunting.
		var to_10 := (LevelRules.xp_for_level(10) - young) / per_day
		var to_max := (LevelRules.xp_for_level(LevelRules.def().max_level) - young) / per_day
		gut.p("%s: an adult earns %.0f XP a day: level 10 %.1f days later, level %d %.0f days later" % [id, per_day, to_10, LevelRules.def().max_level, to_max])
		assert_between(per_day, 60.0, 200.0, "%s: a hunting adult earns %.0f XP a day" % [id, per_day])
		assert_between(to_10, 4.0, 20.0, "%s: level 10 comes %.1f days after the adult day" % [id, to_10])
		assert_gt(to_max, 40.0, "%s: the last level takes a long life (%.0f days)" % [id, to_max])


## Health times the best melee hit: a fight between two dragons that trade
## blows goes to the one with the larger product.
func _fight_power(species: DragonDef, stage: GrowthStageDef, ranks: Dictionary) -> float:
	var d := UpgradeRules.apply(GrowthRules.grown_def(species, stage), ranks)
	return d.max_health * maxf(d.bite_damage, d.claw_damage)


func _every_rank() -> Dictionary:
	var ranks := {}
	for u in UpgradeRules.all():
		ranks[String(u.id)] = u.max_rank
	return ranks


func test_no_upgrade_makes_a_juvenile_beat_an_adult() -> void:
	var adult := GrowthRules.adult(GrowthRules.stages())
	var juvenile := GrowthRules.by_id(&"juvenile")
	assert_not_null(juvenile)
	if juvenile == null:
		return
	var all := _every_rank()
	for id in ContentRegistry.ids(&"dragons"):
		var species := DragonDef.load_by_id(id)
		var plain_adult := _fight_power(species, adult, {})
		var best_juvenile := _fight_power(species, juvenile, all)
		assert_lt(best_juvenile, plain_adult * 0.75,
				"%s: a juvenile with every upgrade (%.0f) is well below a plain adult (%.0f)" % [id, best_juvenile, plain_adult])
		# Its ability too.
		if species.ability != &"":
			var ab := AbilityDef.load_by_id(species.ability)
			var young := UpgradeRules.apply_ability(GrowthRules.grown_ability(ab, juvenile), all)
			var grown := GrowthRules.grown_ability(ab, adult)
			assert_lt(young.damage + young.damage_per_second, grown.damage + grown.damage_per_second,
					"%s: a juvenile's ability with every rank is no stronger than a plain adult's" % id)


## An adolescent with the points of a typical hunting life (all spent on
## health and claws) does not beat a plain adult either.
func test_a_typical_adolescent_does_not_beat_an_adult() -> void:
	var stages := GrowthRules.stages()
	var adult := GrowthRules.adult(stages)
	var deer := _deer()
	if deer == null:
		return
	for s in stages:
		if s.is_egg or s == adult:
			continue
		for id in ContentRegistry.ids(&"dragons"):
			var species := DragonDef.load_by_id(id)
			var points := LevelRules.points(_xp(species, 0.0, adult.from_day, deer, true))
			var hide := mini(points - points / 2, 5)
			var claws := mini(points / 2, 5)
			var power := _fight_power(species, s, {"tough_hide": hide, "strong_claws": claws})
			assert_lt(power, _fight_power(species, adult, {}),
					"%s %s with %d points on hide and claws does not beat a plain adult" % [id, s.id, points])

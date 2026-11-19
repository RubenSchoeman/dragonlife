class_name BalanceTable
extends RefCounted
## Every number a player meets in one life, worked out from the content in
## one place (Phase 13 task 6, balance pass): the stages (bars, drains,
## fight power), the foods and prey, the mother's food, the levels, and the
## wild dragons. Plain: no scene tree. The console command `balance` prints
## it (markdown tables, pasted into docs/design/polish.md, "Balance table");
## `test_balance_table` checks the relations the design notes promised.

## A typical mix of resting, walking and flying (VitalsActivity.DRAIN).
const TYPICAL_DRAIN := 1.3
## Real seconds a guardian's foraging trip takes besides waiting out of
## sight (flying 250 m out and back, landing, putting it down; the `mother`
## scenario measures ~35–45 s).
const TRIP_FLIGHT_SECONDS := 40.0
## Steps per in-game day when summing the food a life uses.
const STEPS := 40
const SECTIONS: Array[String] = ["stages", "foods", "mother", "levels", "fight", "humans"]
## The dragon stages a human player is weighed against (the ones that fly).
const HUMAN_FOES: Array[StringName] = [&"juvenile", &"adolescent", &"adult"]


## Real seconds of one in-game day at time scale 1.
static func day_seconds() -> float:
	return WorldClock.new().day_length


## Health times the best melee hit: a fight between two dragons that trade
## blows goes to the one with the larger product.
static func fight_power(d: DragonDef) -> float:
	return d.max_health * maxf(d.bite_damage, d.claw_damage)


## Real minutes a stage lasts at time scale 1 (INF for the last).
static func stage_minutes(stage: GrowthStageDef) -> float:
	var next := GrowthRules.next_stage(stage)
	return INF if next == null else (next.from_day - stage.from_day) * day_seconds() / 60.0


## One row per stage of `species`: {"stage", "from_day", "minutes", "size",
## "health", "food", "food_minutes" (full to empty at rest), "water",
## "water_minutes", "run", "flies", "bite", "claw", "power", "power_share"
## (of an adult's), "ability" (damage per use or second; 0 = none)}.
static func stages(species: DragonDef) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var adult := fight_power(GrowthRules.grown_def(species, GrowthRules.adult(GrowthRules.stages())))
	var ab := AbilityDef.load_by_id(species.ability) if species.ability != &"" else null
	for s in GrowthRules.stages():
		var d := GrowthRules.grown_def(species, s)
		var a := GrowthRules.grown_ability(ab, s)
		out.append({
			"stage": s.id, "from_day": s.from_day, "minutes": stage_minutes(s), "size": s.size,
			"health": d.max_health, "food": d.max_food,
			"food_minutes": INF if d.food_drain <= 0.0 else d.max_food / d.food_drain / 60.0,
			"water": d.max_water,
			"water_minutes": INF if d.water_drain <= 0.0 else d.max_water / d.water_drain / 60.0,
			"run": d.run_speed, "flies": s.can_fly, "bite": d.bite_damage, "claw": d.claw_damage,
			"power": fight_power(d), "power_share": fight_power(d) / maxf(adult, 0.001),
			"ability": 0.0 if a == null else a.damage + a.damage_per_second,
		})
	return out


## One row per food: {"food", "value", "water"}; and per prey animal:
## {"animal", "health", "meat" (food points), "food", "kill_xp", "adult_bars"
## (an adult's food bars in one kill), "adult_minutes" (real minutes of an
## adult's typical life it feeds)}.
static func foods() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in FoodDef.all_ids():
		var f := FoodDef.load_by_id(StringName(id))
		out.append({"food": f.id, "value": f.food, "water": f.water})
	return out


static func prey(species: DragonDef) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var adult := GrowthRules.grown_def(species, GrowthRules.adult(GrowthRules.stages()))
	for id in ContentRegistry.ids("fauna"):
		var a := ContentRegistry.get_def("fauna", StringName(id)) as FaunaDef
		var meat := a.meat_for(1.0)
		out.append({
			"animal": a.id, "health": a.health_for(1.0), "meat": meat, "food": a.meat_food,
			"kill_xp": LevelRules.kill_xp(a.mass_for(1.0)),
			"adult_bars": meat / adult.max_food,
			"adult_minutes": meat / (adult.food_drain * TYPICAL_DRAIN) / 60.0,
		})
	return out


## One row per stage the mother feeds: {"stage", "share" (food), "bar",
## "hungry_at" (food left when she goes again: room for HUNGRY_ROOM of a
## share), "rest_wait" and "busy_wait" (real minutes from a full bar to
## hungry at rest, and running or flying the whole time), "trip" (real
## minutes from hungry to the next share at worst: the clock, the wait out
## of sight and the flight), "left_busy" (real minutes of food left at the
## hungry mark, busy), "leftover_minutes" (what it has no room for lies
## until it has: real minutes at a typical drain, against the rot time
## "rot_minutes"), "used_per_hour" (food a real hour at a typical drain:
## what she now brings) and "clock_per_hour" (what the clock alone brought
## before the balance pass, if eaten)}.
static func mother(species: DragonDef) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var food := FoodDef.load_by_id(species.mother_food)
	if food == null:
		return out
	var interval := MotherBrain.FEED_INTERVAL_HOURS / 24.0 * day_seconds()
	var trip := interval + MotherBrain.FORAGE_SECONDS + TRIP_FLIGHT_SECONDS
	var busiest: float = VitalsActivity.DRAIN.max()
	for s in GrowthRules.stages():
		if s.is_egg or not s.mother_feeds:
			continue
		var d := GrowthRules.grown_def(species, s)
		var share := s.mother_portions * food.food
		var gap := share * MotherBrain.HUNGRY_ROOM
		var typical := d.food_drain * TYPICAL_DRAIN
		out.append({
			"stage": s.id, "share": share, "bar": d.max_food, "hungry_at": d.max_food - gap,
			"rest_wait": gap / d.food_drain / 60.0,
			"busy_wait": gap / (d.food_drain * busiest) / 60.0,
			"trip": trip / 60.0,
			"left_busy": (d.max_food - gap) / (d.food_drain * busiest) / 60.0,
			"leftover_minutes": maxf(share - gap, 0.0) / typical / 60.0,
			"rot_minutes": GuardianService.FOOD_ROT_SECONDS / 60.0,
			"used_per_hour": typical * 3600.0,
			"clock_per_hour": share * 3600.0 / trip,
		})
	return out


## Food a dragon of `species` uses from day `from` to day `to` at a typical
## drain: {"fed" (stages the mother feeds), "hunted"}.
static func food_used(species: DragonDef, from: float, to: float) -> Dictionary:
	var fed := 0.0
	var hunted := 0.0
	var step := 1.0 / STEPS
	var day := day_seconds()
	var t := from
	while t < to - 0.0001:
		var stage := GrowthRules.stage_for(t + step * 0.5)
		if not stage.is_egg:
			var used := GrowthRules.grown_def(species, stage).food_drain * TYPICAL_DRAIN * step * day
			if stage.mother_feeds:
				fed += used
			else:
				hunted += used
		t += step
	return {"fed": fed, "hunted": hunted}


## XP from day `from` to `to` for a dragon that eats what it uses and hunts
## `prey` for the food the mother does not bring (`hunts` false: it eats
## things it does not kill).
static func life_xp(species: DragonDef, from: float, to: float, prey_def: FaunaDef, hunts: bool = true) -> float:
	var food := food_used(species, from, to)
	var xp := LevelRules.food_xp(food["fed"] + food["hunted"])
	xp += LevelRules.days_xp(LevelRules.days_crossed(from, to))
	xp += LevelRules.stages_crossed(from, to) * LevelRules.stage_xp()
	if hunts and prey_def != null:
		xp += float(food["hunted"]) / prey_def.meat_for(1.0) * LevelRules.kill_xp(prey_def.mass_for(1.0))
	return xp


## One row per stage start and for the days after: {"day", "stage", "xp",
## "level"} of a typical hunting life (deer after the mother).
static func levels(species: DragonDef) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var deer := ContentRegistry.get_def("fauna", &"deer") as FaunaDef
	var days: Array[float] = []
	for s in GrowthRules.stages():
		if not s.is_egg:
			days.append(s.from_day)
	var adult := GrowthRules.adult(GrowthRules.stages()).from_day
	for extra in [5.0, 10.0, 20.0, 40.0]:
		days.append(adult + extra)
	for day in days:
		var xp := life_xp(species, 0.0, day, deer)
		out.append({"day": day, "stage": GrowthRules.stage_for(day).id, "xp": xp, "level": LevelRules.level_for(xp)})
	return out


## One row per wild stage against the player's stages: {"wild", "player",
## "power_ratio" (player / wild), "player_hits" (strikes, teeth and claw in
## turn, for the player to kill it), "wild_hits"}.
static func fight(species: DragonDef) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for w: StringName in Territories.STAGES:
		var wild := GrowthRules.grown_def(species, GrowthRules.by_id(w))
		for s in GrowthRules.stages():
			if s.is_egg:
				continue
			var p := GrowthRules.grown_def(species, s)
			out.append({
				"wild": w, "player": s.id, "power_ratio": fight_power(p) / maxf(fight_power(wild), 0.001),
				"player_hits": strikes_to_kill(p, wild.max_health), "wild_hits": strikes_to_kill(wild, p.max_health),
			})
	return out


## Strikes (teeth and claw in turn, teeth first) until `health` is dealt;
## each lands times `factor` (a shield's share kept off: 1 − block_share).
static func strikes_to_kill(attacker: DragonDef, health: float, factor: float = 1.0) -> int:
	var dealt := 0.0
	var n := 0
	while dealt < health and n < 999:
		dealt += (attacker.bite_damage if n % 2 == 0 else attacker.claw_damage) * maxf(factor, 0.0)
		n += 1
	return n


## A human player (on foot, no upgrades, its first weapons at a full draw)
## against each flying stage of `species` (Phase 22 Part E): {"stage",
## "health" (the dragon's), "arrows", "bow_seconds" (a full draw and the
## pause after each), "bolts", "sword" (blows), "strikes" (the dragon's
## bites and claws to kill the human), "shield_strikes" (behind a raised
## shield), "ability" ("breath"/"shot"/""), "ability_kill" (seconds of
## breath, or shots, to kill the human)}.
static func humans(species: DragonDef) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var man := HumanPlayerDef.default_def()
	var bow := WeaponDef.by_id(&"bow")
	var bolt := WeaponDef.by_id(&"crossbow")
	var sword := WeaponDef.by_id(&"sword")
	var ab := AbilityDef.load_by_id(species.ability) if species.ability != &"" else null
	for id in HUMAN_FOES:
		var s := GrowthRules.by_id(id)
		var d := GrowthRules.grown_def(species, s)
		var a := GrowthRules.grown_ability(ab, s)
		var arrows := ceili(d.max_health / maxf(bow.damage, 0.001))
		var kind := "" if a == null else "breath" if a.is_breath() else "shot"
		var kill := INF
		if kind == "breath" and a.damage_per_second > 0.0:
			kill = man.max_health / a.damage_per_second
		elif kind == "shot" and a.damage > 0.0:
			kill = ceilf(man.max_health / a.damage)
		out.append({
			"stage": id, "health": d.max_health, "arrows": arrows, "bow_seconds": arrows * (bow.draw_time + bow.swing_time),
			"bolts": ceili(d.max_health / maxf(bolt.damage, 0.001)), "sword": ceili(d.max_health / maxf(sword.damage, 0.001)),
			"strikes": strikes_to_kill(d, man.max_health), "shield_strikes": strikes_to_kill(d, man.max_health, 1.0 - sword.block_share),
			"ability": kind, "ability_kill": kill,
		})
	return out


## Text of one section (or all with ""), for the console and the docs.
static func describe(section: String = "", species_id: StringName = &"fire") -> String:
	var species := DragonDef.load_by_id(species_id)
	var parts: PackedStringArray = []
	if section == "" or section == "stages":
		parts.append("Stages (%s; real minutes at time scale 1, bars at rest)" % species.id)
		parts.append("| Stage | From day | Lasts min | Size | Health | Food | Food min | Water | Water min | Run m/s | Flies | Bite | Claw | Fight power | Of adult | Ability |")
		parts.append("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
		for r in stages(species):
			parts.append("| %s | %.1f | %s | %.2f | %.0f | %.0f | %s | %.0f | %s | %.1f | %s | %.1f | %.1f | %.0f | %.0f %% | %.1f |" % [r["stage"], r["from_day"],
					_num(r["minutes"]), r["size"], r["health"], r["food"], _num(r["food_minutes"]), r["water"], _num(r["water_minutes"]),
					r["run"], "yes" if r["flies"] else "no", r["bite"], r["claw"], r["power"], r["power_share"] * 100.0, r["ability"]])
	if section == "" or section == "foods":
		parts.append("Foods")
		parts.append("| Food | Food | Water |")
		parts.append("|---|---|---|")
		for r in foods():
			parts.append("| %s | %.0f | %.0f |" % [r["food"], r["value"], r["water"]])
		parts.append("Prey (one kill, scale 1; against an adult %s)" % species.id)
		parts.append("| Animal | Health | Meat | Food | Kill XP | Adult bars | Adult min |")
		parts.append("|---|---|---|---|---|---|---|")
		for r in prey(species):
			parts.append("| %s | %.0f | %.0f | %s | %.0f | %.2f | %.1f |" % [r["animal"], r["health"], r["meat"], r["food"], r["kill_xp"], r["adult_bars"], r["adult_minutes"]])
	if section == "" or section == "mother":
		parts.append("The mother's food (%s; real minutes; per real hour at a typical drain ×%.1f; before: the clock alone, every trip eaten)" % [species.id, TYPICAL_DRAIN])
		parts.append("| Stage | Share | Bar | Goes again at | Full→hungry rest min | busy min | Trip min | Food left busy min | Leftover eaten in min | Rots in min | Brought = used /h | Before /h |")
		parts.append("|---|---|---|---|---|---|---|---|---|---|---|---|")
		for r in mother(species):
			parts.append("| %s | %.0f | %.0f | %.0f | %.1f | %.1f | %.1f | %.1f | %.1f | %.0f | %.0f | %.0f |" % [r["stage"], r["share"], r["bar"], r["hungry_at"],
					r["rest_wait"], r["busy_wait"], r["trip"], r["left_busy"], r["leftover_minutes"], r["rot_minutes"], r["used_per_hour"], r["clock_per_hour"]])
	if section == "" or section == "levels":
		parts.append("Levels (a typical hunting life: mother's food, then deer)")
		parts.append("| Day | Stage | XP | Level |")
		parts.append("|---|---|---|---|")
		for r in levels(species):
			parts.append("| %.1f | %s | %.0f | %d |" % [r["day"], r["stage"], r["xp"], r["level"]])
		var need: PackedStringArray = []
		for l in [2, 3, 5, 7, 10, 15, 20, 30]:
			need.append("%d: %.0f" % [l, LevelRules.xp_for_level(l)])
		parts.append("XP for level " + ", ".join(need))
	if section == "" or section == "fight":
		parts.append("Fights (%s player against a wild %s, no upgrades; power ratio > 1: the player wins a trade of blows)" % [species.id, species.id])
		parts.append("| Wild | Player | Power ratio | Player's strikes to kill | Wild's strikes to kill |")
		parts.append("|---|---|---|---|---|")
		for r in fight(species):
			parts.append("| %s | %s | %.2f | %d | %d |" % [r["wild"], r["player"], r["power_ratio"], r["player_hits"], r["wild_hits"]])
	if section == "" or section == "humans":
		parts.append("A human player against a %s dragon (on foot, full draws; the dragon's bite and claw in turn; ability: seconds of breath or shots)" % species.id)
		parts.append("| Dragon | Health | Arrows | Bow s | Bolts | Sword blows | Its strikes to kill | Behind a shield | Its ability to kill |")
		parts.append("|---|---|---|---|---|---|---|---|---|")
		for r in humans(species):
			var ab_text := "–" if r["ability"] == "" else ("%.1f s" % r["ability_kill"] if r["ability"] == "breath" else "%d shots" % int(r["ability_kill"]))
			parts.append("| %s | %.0f | %d | %.0f | %d | %d | %d | %d | %s |" % [r["stage"], r["health"], r["arrows"], r["bow_seconds"],
					r["bolts"], r["sword"], r["strikes"], r["shield_strikes"], ab_text])
	if parts.is_empty():
		return "No section %s (%s)" % [section, ", ".join(SECTIONS)]
	return "\n".join(parts)


static func _num(x: float) -> String:
	return "–" if is_inf(x) else "%.0f" % x

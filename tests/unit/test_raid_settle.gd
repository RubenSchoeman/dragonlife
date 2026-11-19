extends GutTest
## Off-screen raids (Phase 21 task 4): RaidRules.settle weighs the party
## against the mate, the youngest egg or young is the one taken, the text
## the players get; GarrisonService strikes the fallen off and spares only
## men not in the game; the nest keeps its raid news in the save.
## See docs/design/raids.md, "Off-screen raids".


func _footmen(n: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for i in n:
		out.append(&"footman")
	return out


func test_powers() -> void:
	var f := RaidRules.human_power(HumanDef.by_id(&"footman"))
	assert_almost_eq(f.x, 75.0, 0.01, "60 health behind 0.2 armour")
	assert_almost_eq(f.y, 5.0, 0.01, "6 a swing, a swing per 1.2 s")
	var k := RaidRules.human_power(HumanDef.by_id(&"knight"))
	assert_gt(k.x, f.x * 5.0, "a knight is far tougher")
	assert_eq(RaidRules.party_power(_footmen(3)), f * 3.0)
	assert_eq(RaidRules.human_power(null), Vector2.ZERO)
	var fire := DragonDef.load_by_id(&"fire")
	var m := RaidRules.mate_power(fire, 100.0)
	assert_eq(m.x, 100.0)
	assert_almost_eq(m.y, (fire.bite_damage + fire.claw_damage) * 0.5 / StrikeTurn.PAUSE, 0.001)
	assert_eq(RaidRules.mate_power(fire, 0.0), Vector2.ZERO, "no mate (or none left)")
	assert_eq(RaidRules.mate_power(null, 100.0), Vector2.ZERO)
	assert_eq(RaidRules.strength(Vector2(10.0, 3.0)), 30.0)


func test_no_mate_raiders_win_and_lose_none() -> void:
	var r := RaidRules.settle(3, RaidRules.party_power(_footmen(3)), Vector2.ZERO, 0.0, 1)
	assert_true(r["raiders_win"])
	assert_eq((r["lost"] as Array).size(), 0, "nobody stood in their way")
	assert_eq(r["mate_loss"], 0.0)


func test_full_mate_beats_a_level_one_party_but_is_hurt() -> void:
	var fire := DragonDef.load_by_id(&"fire")
	var mate := RaidRules.mate_power(fire, 100.0)
	var party := RaidRules.party_power(_footmen(3))
	for s in 20:
		var r := RaidRules.settle(3, party, mate, 100.0, s)
		assert_false(r["raiders_win"], "the mate wins at home (seed %d)" % s)
		var lost: Array = r["lost"]
		assert_between(lost.size(), 1, 3, "a beaten party loses at least one")
		assert_between(float(r["mate_loss"]), 1.0, 99.0, "the winner is hurt, not killed")
	# The closer the fight, the dearer the win.
	var easy := RaidRules.settle(1, RaidRules.party_power(_footmen(1)), mate, 100.0, 1)
	var hard := RaidRules.settle(3, party, mate, 100.0, 1)
	assert_lt(float(easy["mate_loss"]), float(hard["mate_loss"]))


func test_full_mate_holds_to_level_five() -> void:
	var fire := DragonDef.load_by_id(&"fire")
	var mate := RaidRules.mate_power(fire, 100.0)
	assert_false(RaidRules.settle(4, RaidRules.party_power(_footmen(4)), mate, 100.0, 1)["raiders_win"], "4 footmen (levels 2-5) are driven off")
	assert_true(RaidRules.settle(5, RaidRules.party_power(_footmen(5)), mate, 100.0, 1)["raiders_win"], "5 (level 6 on) win")
	var r := RaidRules.settle(3, RaidRules.party_power(_footmen(3)), mate, 100.0, 1)
	assert_between(100.0 - float(r["mate_loss"]), 65.0, 80.0, "a level-1 party costs a full mate about a quarter")


func test_hurt_mate_loses_and_keeps_a_floor() -> void:
	var fire := DragonDef.load_by_id(&"fire")
	var party := RaidRules.party_power(_footmen(3))
	var r := RaidRules.settle(3, party, RaidRules.mate_power(fire, 40.0), 100.0, 7)
	assert_true(r["raiders_win"], "a hurt mate is beaten")
	assert_almost_eq(float(r["mate_loss"]), 40.0 * RaidRules.MATE_HURT, 0.001)
	r = RaidRules.settle(3, party, RaidRules.mate_power(fire, 12.0), 100.0, 7)
	assert_almost_eq(float(r["mate_loss"]), 2.0, 0.001, "never below MATE_FLOOR of full")
	# A big party barely notices a weak mate.
	var big := RaidRules.settle(9, RaidRules.party_power(_footmen(9)), RaidRules.mate_power(fire, 10.0), 100.0, 3)
	assert_true(big["raiders_win"])
	assert_lt((big["lost"] as Array).size(), 3)


func test_settle_is_seeded() -> void:
	var fire := DragonDef.load_by_id(&"fire")
	var a := RaidRules.settle(5, RaidRules.party_power(_footmen(5)), RaidRules.mate_power(fire, 90.0), 100.0, 42)
	var b := RaidRules.settle(5, RaidRules.party_power(_footmen(5)), RaidRules.mate_power(fire, 90.0), 100.0, 42)
	assert_eq(a, b, "the same raid plays out the same")
	assert_eq(RaidRules.settle(0, Vector2.ZERO, Vector2.ZERO, 0.0, 1)["lost"], [], "no party, no fight")


func test_victim_is_the_youngest() -> void:
	var young: Array[Dictionary] = [{"id": 1, "age": 3.0}, {"id": 2, "age": 0.01}, {"id": 3, "age": 0.5}]
	assert_eq(RaidRules.victim(young), 1, "the egg laid last")
	young.remove_at(1)
	assert_eq(RaidRules.victim(young), 1, "then the youngest young")
	assert_eq(RaidRules.victim([] as Array[Dictionary]), -1)
	young = [{"id": 4, "age": 0.0}, {"id": 5, "age": 0.0}]
	assert_eq(RaidRules.victim(young), 1, "a clutch of one age: the one laid last")


func test_away_text() -> void:
	assert_eq(RaidRules.away_text("fort", true, "egg", "", 0, 3),
			"Raiders from the fort came to your nest while you were away: an egg was lost.")
	assert_eq(RaidRules.away_text("fort", true, "hatchling", "hurt", 1, 3),
			"Raiders from the fort came to your nest while you were away: your hatchling was killed, your mate was hurt (1 of 3 raiders fell).")
	assert_eq(RaidRules.away_text("castle", false, "", "won hurt", 2, 4),
			"Raiders from the castle came to your nest while you were away: your mate drove them off but was hurt (2 of 4 raiders fell).")
	assert_eq(RaidRules.away_text("fort", true, "", "", 0, 3),
			"Raiders from the fort came to your nest while you were away and found nothing to take.")


func test_garrison_spares_men_not_in_the_game_and_strikes_off() -> void:
	var sim := FaunaSim.new(null)
	var service := GarrisonService.new(sim)
	var site := CastleSite.new()
	site.def = CastleDef.by_id(&"fort")
	site.id = &"f"
	site.footprint = site.def.footprint
	service.extra.append(site)
	var g := service.garrison_of(site)
	var free := service.unspawned(site)
	assert_false(free.has(CastleGarrison.HORSE) or free.has(CastleGarrison.CATAPULT))
	assert_eq(free[&"footman"], g.count(&"footman"), "none live: all free")
	var before := g.humans_left()
	service.strike_off(site, [&"footman", &"footman"] as Array[StringName])
	assert_eq(g.humans_left(), before - 2)
	assert_gt(sim.castle_losses[&"f"], 0.0, "the losses reach the sim (morale)")
	var all: Array[StringName] = []
	for role: StringName in service.unspawned(site):
		for i in g.count(role):
			all.append(role)
	service.strike_off(site, all)
	assert_true(g.is_cleared() and g.cleared, "the last one fell: cleared")
	assert_eq(service.take_cleared(), [&"f"] as Array[StringName])


func test_nest_keeps_raid_news() -> void:
	var n := BuiltNest.new()
	n.id = 4
	n.species = &"fire"
	assert_false(n.to_dict().has("raid_news"), "nothing to keep")
	n.raid_news.append("Raiders came.")
	var back := BuiltNest.from_dict(n.to_dict())
	assert_eq(back.raid_news, PackedStringArray(["Raiders came."]))
	assert_eq(BuiltNest.from_dict({"id": 4, "species": "fire", "position": [0, 0, 0]}).raid_news.size(), 0, "older saves have none")


func test_away_mate_heals_between_raids() -> void:
	var fire := DragonDef.load_by_id(&"fire")
	var n := BuiltNest.new()
	n.mate = {"species": "fire"}
	assert_eq(MateService.health_now(n, fire, 100.0, 50.0), 100.0, "no health kept: full")
	n.mate["health"] = 24.0
	assert_eq(MateService.health_now(n, fire, 100.0, 50.0), 24.0, "older saves (no time) have not healed")
	MateService.keep_health(n, 24.0, 1000.0)
	assert_eq(n.mate["health_at"], 1000.0)
	assert_almost_eq(MateService.health_now(n, fire, 100.0, 1100.0), 24.0 + fire.health_regen * 100.0, 0.01, "heals at its regen")
	assert_eq(MateService.health_now(n, fire, 100.0, 900.0), 24.0, "never less than kept")
	# Raids are 2 days or more apart: a hurt mate is whole again by the next.
	var day := WorldClock.DEFAULT_DAY_LENGTH
	assert_eq(MateService.health_now(n, fire, 100.0, 1000.0 + 2.0 * day), 100.0, "whole again two days on")

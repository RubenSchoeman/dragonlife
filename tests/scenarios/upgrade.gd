extends AbilityScenario
## Phase 11 task 2: upgrades as data. With points from levels the player
## buys ranks (`upgrade <id>`): more health (bars keep their share), a
## harder bite on an NPC dragon, a stronger breath, faster digging, less
## hunger. Buying is refused without points or past the last rank; `upgrade
## reset` gives the points back; the ranks are in the save record and give
## the same numbers when loaded; a new life starts without them.
## See docs/design/levelling.md.
const TAGS := ["smoke"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var d := dragon()
	var s := session()
	var p := player()
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	check(d.experience.upgrades.is_empty(), "A new dragon has no upgrades")
	var said := DebugConsole.execute("upgrade tough_hide")
	check(said.contains("costs"), "Nothing can be bought at level 1 (%s)" % said)

	# Enough XP for 12 points.
	DebugConsole.execute("xp set %f" % LevelRules.xp_for_level(13))
	check(s.upgrade_points(d) == 12, "Level 13 gives 12 points (%d)" % s.upgrade_points(d))
	note("list", DebugConsole.execute("upgrade"))

	# Health: more of it, the bar keeps its share.
	var health := d.vitals.health
	var max0 := health.max_value
	var size0 := d.size()
	var capsule0 := ((d.get_node("Body") as CollisionShape3D).shape as CapsuleShape3D).radius
	health.set_value(max0 * 0.5)
	said = DebugConsole.execute("upgrade tough_hide")
	note("tough_hide", said)
	check(said.contains("rank 1"), "Tough hide is bought (%s)" % said)
	check(is_equal_approx(health.max_value, max0 * 1.1), "Health is 10 %% more (%.1f -> %.1f)" % [max0, health.max_value])
	check(absf(health.fraction() - 0.5) < 0.01, "and the bar keeps its share (%.2f)" % health.fraction())
	# Owner request 2026-11-24: Tough hide makes the dragon bigger.
	var grow := 1.0 + UpgradeRules.by_id(&"tough_hide").size
	check(is_equal_approx(d.size(), size0 * grow), "The dragon is bigger (%.2f -> %.2f)" % [size0, d.size()])
	var capsule1 := ((d.get_node("Body") as CollisionShape3D).shape as CapsuleShape3D).radius
	check(is_equal_approx(capsule1, capsule0 * grow), "and so is its body (%.3f -> %.3f m)" % [capsule0, capsule1])
	if d.model != null:
		check(is_equal_approx(d.model.def.model_scale, d.def.model_scale), "and its model")
	check(s.upgrade_points(d) == 11, "One point is spent (%d left)" % s.upgrade_points(d))

	# Strength: a bite on a still NPC dragon takes more.
	said = DebugConsole.execute("npc earth adult 4.5")
	check(s.npcs.size() == 1, "A still NPC dragon to bite (%s)" % said)
	if s.npcs.is_empty():
		return
	var foe: Dragon = (s.npcs.values()[0] as NpcDragon).dragon
	await wait_physics_frames(3)
	var bite0 := await _bite(d, foe)
	check(absf(bite0 - d.def.bite_damage) < 0.01 and bite0 > 0.0, "A bite takes the bite's damage (%.1f)" % bite0)
	DebugConsole.execute("upgrade strong_claws")
	DebugConsole.execute("upgrade strong_claws")
	var bite1 := await _bite(d, foe)
	note("bites", [bite0, bite1])
	check(absf(bite1 - bite0 * 1.2) < 0.05, "Two ranks of strong claws bite 20 %% harder (%.1f -> %.1f)" % [bite0, bite1])

	# The ability: the breath grows.
	var breath0 := d.ability.damage_per_second if d.ability != null else 0.0
	said = DebugConsole.execute("upgrade inner_fire")
	check(d.ability != null and is_equal_approx(d.ability.damage_per_second, breath0 * 1.1), "Inner fire: the breath does 10 %% more (%.1f -> %.1f; %s)" % [breath0, d.ability.damage_per_second if d.ability else 0.0, said])

	# Hunger: food drains more slowly.
	var drain0 := d.def.food_drain
	DebugConsole.execute("upgrade lean_body")
	check(is_equal_approx(d.def.food_drain, drain0 * 0.94), "Lean body: food drain 6 %% less (%.4f -> %.4f)" % [drain0, d.def.food_drain])

	# Digging (away from the NPC): five ranks of digger, more bites in the same time.
	check(await _move_to_dry_ground(d, 40.0), "The dragon lands away from the NPC")
	var digs0 := await _dig_for(d, p, 3.0)
	for i in 5:
		DebugConsole.execute("upgrade digger")
	check(int(d.experience.upgrades.get("digger", 0)) == 5, "Digger is at rank 5")
	check(await _move_to_dry_ground(d, 40.0), "The dragon lands on fresh ground")
	var digs1 := await _dig_for(d, p, 3.0)
	note("digs", [digs0, digs1, DigRules.interval_ticks(d.def, 1.0, Engine.physics_ticks_per_second), p.last_dig_refusal])
	check(digs0 >= 4 and float(digs1) >= digs0 * 1.4, "Digging is faster with digger (%d -> %d bites in 3 s)" % [digs0, digs1])

	# Out of points.
	check(s.upgrade_points(d) == 2, "Two points left (%d)" % s.upgrade_points(d))
	DebugConsole.execute("upgrade endurance")
	DebugConsole.execute("upgrade endurance")
	said = DebugConsole.execute("upgrade endurance")
	check(said.contains("costs") and int(d.experience.upgrades.get("endurance", 0)) == 2, "No points, no rank (%s)" % said)
	# A full tier takes more (owner request 2026-11-24): a sixth rank of
	# digger with a new point, refused only at the cap.
	DebugConsole.execute("xp add %f" % (LevelRules.xp_for_level(LevelRules.level_for(d.experience.xp) + 1) - d.experience.xp + 0.5))
	said = DebugConsole.execute("upgrade digger")
	check(int(d.experience.upgrades.get("digger", 0)) == 6, "A sixth rank of digger starts the next tier (%s)" % said)
	d.experience.upgrades["digger"] = UpgradeRules.rank_cap(UpgradeRules.by_id(&"digger"))
	said = DebugConsole.execute("upgrade digger")
	check(said.contains("last rank"), "No rank past the cap (%s)" % said)
	d.experience.upgrades["digger"] = 6
	note("xp", DebugConsole.execute("xp"))

	# Saved, and loaded the way a joining player is.
	s._remember_player(p)
	var saved: Dictionary = (s._saved_players[p.player_name] as Dictionary).duplicate(true)
	check(int((saved["upgrades"] as Dictionary).get("tough_hide", 0)) == 1, "The ranks are in the save record (%s)" % [saved["upgrades"]])
	var max_up := health.max_value
	var value_up := health.value
	var bite_up := d.def.bite_damage
	DebugConsole.execute("upgrade reset")
	check(d.experience.upgrades.is_empty() and is_equal_approx(health.max_value, max0) and s.upgrade_points(d) == LevelRules.points(d.experience.xp),
			"upgrade reset takes them back (%d points)" % s.upgrade_points(d))
	d.experience.from_dict(saved)
	d.regrow()
	d.vitals.from_dict(saved["vitals"])
	check(is_equal_approx(health.max_value, max_up) and absf(health.value - value_up) < 0.01 and is_equal_approx(d.def.bite_damage, bite_up),
			"Loaded, the numbers and the health come back (%.1f / %.1f)" % [health.value, health.max_value])

	# A new life starts without them.
	DebugConsole.execute("egg")
	await wait_physics_frames(2)
	check(d.experience.upgrades.is_empty(), "A fresh egg has no upgrades")
	var plain := GrowthRules.grown_def(d.species, d.stage)
	check(is_equal_approx(d.def.max_health, plain.max_health) and is_equal_approx(d.def.bite_damage, plain.bite_damage), "and its numbers are its stage's")


## Health the foe loses to one bite.
func _bite(d: Dragon, foe: Dragon) -> float:
	foe.vitals.health.fill()
	var before := foe.vitals.health.value
	d.input.bite = false
	await wait_physics_frames(2)
	d.input.bite = true
	await wait_physics_frames(3)
	d.input.bite = false
	await wait_seconds(1.0)
	return before - foe.vitals.health.value


## Bites the server accepts in `seconds` when one is asked for every tick,
## each at fresh ground in reach (so only the dig rate limits them).
func _dig_for(d: Dragon, p: NetPlayer, seconds: float) -> int:
	var targets: Array[Vector3] = []
	var chest := d.chest()
	for ring: float in [1.5, 2.5, 3.5]:
		for i in 24:
			var a := TAU * i / 24.0
			var x := d.global_position.x + cos(a) * ring
			var z := d.global_position.z + sin(a) * ring
			var t := Vector3(x, world().shape.height_at(x, z) - 0.2, z)
			if DigRules.in_reach(d.def, chest, t):
				targets.append(t)
	var before := p.digs
	var peer := multiplayer.get_unique_id()
	var ticks := roundi(seconds * Engine.physics_ticks_per_second)
	for i in ticks:
		d.vitals.stamina.fill()  # the rate is measured, not the stamina
		if not targets.is_empty() and session().try_dig(peer, targets[0]) == "":
			targets.pop_front()
		await get_tree().physics_frame
	return p.digs - before


## Moves the dragon about `dist` m away onto ground above the sea, and
## waits for it to stand there.
func _move_to_dry_ground(d: Dragon, dist: float) -> bool:
	var from := d.global_position
	for i in 16:
		var a := TAU * i / 16.0
		var x := from.x + cos(a) * dist
		var z := from.z + sin(a) * dist
		var h := world().shape.height_at(x, z)
		if h > 3.0:
			session().teleport_local(Vector3(x, h + 3.0, z))
			return await wait_for_landing(30.0)
	return false

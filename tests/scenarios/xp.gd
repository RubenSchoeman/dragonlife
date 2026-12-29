extends Scenario
## Phase 11 task 1: experience. Eating, killing an animal, killing a
## dragon and surviving a day give XP; enough XP is a new level with a HUD
## line; `xp_gain` 0 gives none; a new life starts at 0 XP.
## See docs/design/levelling.md.
const TAGS := ["smoke"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 90.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var fauna := session.fauna
	var player: NetPlayer = session.players[multiplayer.get_unique_id()]
	var lv := LevelRules.def()
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	fauna.paused = true
	check(d.experience.xp == 0.0 and d.experience.level() == 1, "A new dragon starts at level 1 with no XP (%.1f)" % d.experience.xp)

	# Eating: XP for the food that goes into the bar.
	var v := d.vitals
	v.food.set_value(20.0)
	var meat := session.spawn_food(FoodDef.load_by_id(&"meat"), d.mouth())
	var food_before := v.food.value
	d.input.eat = true
	await wait_seconds(3.0)
	d.input.eat = false
	await wait_physics_frames(2)
	var fed := v.food.value - food_before
	note("eaten", [fed, d.experience.xp])
	check(fed > 5.0, "The dragon ate (%.1f food)" % fed)
	check(absf(d.experience.xp - LevelRules.food_xp(fed)) < 0.5, "Eating gives %.2f XP per food point (%.2f XP for %.1f food)" % [lv.xp_per_food, d.experience.xp, fed])
	if meat != null and session.world.items.items.has(meat.id):
		session.remove_food(meat.id)

	# Hunting: XP for the kill, by the animal's mass.
	var xp0 := d.experience.xp
	var rabbit_def := ContentRegistry.get_def("fauna", &"rabbit") as FaunaDef
	fauna.spawn(rabbit_def, 1.0, d.mouth())
	d.input.bite = true
	await wait_physics_frames(3)
	d.input.bite = false
	await wait_physics_frames(3)
	note("bite", player.last_bite)
	check(player.last_bite.begins_with("killed rabbit"), "The bite kills a rabbit (%s)" % player.last_bite)
	check(absf(d.experience.xp - xp0 - LevelRules.kill_xp(rabbit_def.mass)) < 0.01, "A kill gives %.2f XP (got %.2f)" % [LevelRules.kill_xp(rabbit_def.mass), d.experience.xp - xp0])
	var corpse := session.world.items.carried_by(d.net_id)
	if corpse != null:
		session.combat.drop(player)
		session.remove_food(corpse.id)

	# Surviving: a whole day of age crossed gives XP.
	xp0 = d.experience.xp
	d.age_days = floorf(d.age_days) + 0.9995
	await wait_seconds(1.5)
	note("days", [d.age_days, d.experience.xp - xp0])
	check(absf(d.experience.xp - xp0 - lv.xp_per_day) < 0.01, "A day survived gives %.0f XP (got %.2f)" % [lv.xp_per_day, d.experience.xp - xp0])

	# A level: the HUD says so.
	var to_next := LevelRules.xp_for_level(2) - d.experience.xp
	DebugConsole.execute("xp add %f" % (to_next + 0.5))
	check(d.experience.level() == 2, "Enough XP is level 2 (%s)" % DebugConsole.execute("xp"))
	var lines := "\n".join(session.nesting.current_message())
	note("level_message", lines)
	check(lines.contains("Level 2"), "The HUD tells of the new level (%s)" % lines)
	note("xp", DebugConsole.execute("xp"))
	await wait_frames(5)
	await screenshot("level2")

	# Killing a dragon: XP by its size.
	xp0 = d.experience.xp
	var wild := session.add_npc_dragon(d.species, "Foe", d.global_position + Vector3(6.0, 1.0, 0.0), 0.0, GrowthRules.by_id(&"juvenile"))
	await wait_physics_frames(2)
	session.combat.hurt_dragon(wild, 100000.0, d)
	check(wild.vitals.dead, "The foe dragon is dead")
	var want := LevelRules.dragon_kill_xp(wild.stage.size)
	check(absf(d.experience.xp - xp0 - want) < 0.01, "Killing a juvenile dragon gives %.0f XP (got %.2f)" % [want, d.experience.xp - xp0])

	# The world ratio: 0 turns levelling off.
	DebugConsole.execute("setting xp_gain 0")
	xp0 = d.experience.xp
	DebugConsole.execute("xp add 100")
	check(d.experience.xp == xp0, "With xp_gain 0 nothing is earned")
	DebugConsole.execute("setting xp_gain 1")

	# Saved with the player.
	session._remember_player(player)
	var saved: Dictionary = session._saved_players[player.player_name]
	check(absf(float(saved["xp"]) - d.experience.xp) < 0.01, "The XP is in the player's save record")

	# A new life starts again.
	DebugConsole.execute("egg")
	await wait_physics_frames(2)
	check(d.experience.xp == 0.0, "A fresh egg has no XP (%.1f)" % d.experience.xp)
	fauna.paused = false

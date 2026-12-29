extends Scenario
## Phase 21 task 4: raids nobody sees. An adult's nest 200 m from the
## nearest castle holds two eggs. With the dragon 700 m off (the eggs still
## in the game) `raid now` spawns nobody: with no mate the raiders win, the
## egg laid last is taken (its dragon goes too), nobody of theirs falls;
## the player is told at once. With a full mate (the dragon 3 km off) the
## mate drives them off, hurt (its record's health), and the fallen are
## struck off the garrison. A nest whose player is away keeps the news
## until one of its players is in the game. See docs/design/raids.md,
## "Off-screen raids".
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []

const DRAGON_TYPE := &"fire"


func timeout_seconds() -> float:
	return 120.0


func _raiders() -> int:
	var n := 0
	for c: Creature in main().session.fauna.sim.creatures.values():
		if c.raid != 0:
			n += 1
	return n


## Puts the dragon on the ground at (x, z).
func _put(x: float, z: float) -> void:
	main().session.teleport_local(Vector3(x, world().shape.height_at(x, z) + 1.5, z))
	await wait_for_landing(30.0)


func run() -> void:
	var session := main().session
	var w := world()
	var d := dragon()
	var raids := session.raids
	var garrisons := session.fauna.garrisons
	DebugConsole.execute("grow adult")
	DebugConsole.execute("garrison off")
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	var site := w.castle_sites().nearest(d.global_position, CastleCommands.LOOK)
	check(site != null, "A castle nearby")
	if site == null:
		return
	note("site", site.describe())
	var spot := spot_clear_of_farms(site, 200.0)
	await _put(spot.x, spot.z)
	var nest := session.nesting.add(d.player_name, d.species.id, d.global_position, 0.0, 0.6)
	var first := session.brood.lay(nest)
	var second := session.brood.lay(nest)
	check(first != null and second != null, "Two eggs in the nest")
	raids.update()
	var g := garrisons.garrison_of(site)
	var left := g.humans_left()

	# 1. No mate, the dragon 700 m off: the eggs are still in the game.
	await _put(nest.position.x + 700.0, nest.position.z)
	await wait_physics_frames(40)
	check(session.brood.of_nest(nest.id).size() == 2, "At 700 m the eggs are still in the game")
	note("raid_now", DebugConsole.execute("raid now"))
	check(raids.settled == 1 and raids.marches == 0, "Settled where nobody saw (settled %d, marches %d)" % [raids.settled, raids.marches])
	check(_raiders() == 0, "Nobody was spawned")
	var r := raids.last_settled
	note("result", str(r))
	check(r.get("raiders_win", false), "With no mate the raiders win")
	check(nest.young.size() == 1 and int(nest.young[0]["id"]) == first.young_id, "The egg laid last was taken (%d left)" % nest.young.size())
	check(session.brood.of_nest(nest.id).size() == 1, "Its dragon is gone from the game")
	check(g.humans_left() == left, "Nobody stood in their way: the garrison is whole (%d)" % g.humans_left())
	var msg := "\n".join(session.nesting.current_message())
	note("message", msg)
	check(msg.contains("an egg was lost"), "The player is told at once")
	check(nest.raid_news.is_empty(), "Nothing kept for later")
	check(not nest.raid_warned, "The raid is over")

	# 2. A full mate, the dragon 3 km off: it drives them off.
	session.teleport_local(nest.position + Vector3(3000.0, 200.0, 0.0))
	await wait_physics_frames(40)
	check(session.brood.of_nest(nest.id).is_empty(), "Far off: the egg is out of the game")
	nest.mate = {"species": "fire", "health": -1.0, "seed": 5}
	DebugConsole.execute("raid now")
	r = raids.last_settled
	note("result_mate", str(r))
	check(raids.settled == 2, "Settled again")
	check(not r.get("raiders_win", true), "A full mate beats a level %d party of %d" % [raids.level_of(nest), (r.get("roles", []) as Array).size()])
	var lost: Array = r.get("lost", [])
	check(lost.size() >= 1 and g.humans_left() == left - lost.size(), "The fallen are struck off (%d lost, %d left)" % [lost.size(), g.humans_left()])
	check(nest.young.size() == 1, "The egg is kept")
	var health := float(nest.mate.get("health", -1.0))
	check(health > 0.0 and health < 100.0, "The mate is hurt (%.1f, saved in its record)" % health)
	msg = "\n".join(session.nesting.current_message())
	note("message_mate", msg)
	check(msg.contains("drove them off"), "Told the mate won")

	# 3. A hurt mate, raided again at once: it may lose, and lives.
	DebugConsole.execute("raid now")
	r = raids.last_settled
	note("result_hurt", str(r))
	check(float(nest.mate.get("health", 0.0)) >= 100.0 * RaidRules.MATE_FLOOR - 0.01, "The mate lives (%.1f)" % float(nest.mate.get("health", 0.0)))
	if r.get("raiders_win", false):
		check(nest.young.is_empty(), "Beaten: the last egg is taken")
	# Two days on (the shortest gap) the mate is whole again.
	w.clock.seconds += 2.0 * w.clock.day_length
	DebugConsole.execute("raid now")
	r = raids.last_settled
	note("result_healed", str(r))
	check(absf(float(r.get("mate_before", 0.0)) - 100.0) < 0.01, "Two days on the mate fights at full health (%.1f)" % float(r.get("mate_before", 0.0)))

	# 4. A nest whose player is away keeps the news.
	var far := site.centre + Vector3(-200.0, 0.0, 0.0)
	far.y = w.shape.height_at(far.x, far.z)
	var other := session.nesting.add("Away", d.species.id, far, 0.0, 0.6)
	raids.update()
	var t := raids.timer_of(other.id)
	var other_site := garrisons.find(t.get("castle", &""))
	check(other_site != null, "The other nest is raided too")
	if other_site != null:
		raids.settle_away(other, other_site, 0)
		check(other.raid_news.size() == 1, "Its player is away: the news is kept")
		var back := BuiltNest.from_dict(other.to_dict())
		check(back.raid_news == other.raid_news, "And saved")
		other.partner = d.player_name  # one of its players is in the game now
		raids.update()
		check(other.raid_news.is_empty(), "Told when one of its players is in the game")
	note("info", DebugConsole.execute("raid info"))

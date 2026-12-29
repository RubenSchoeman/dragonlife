extends Scenario
## Phase 16 tasks 3 and 5: castles' garrisons. Near a castle its humans are
## there (footmen in the courtyard, archers on the walls); `garrison empty`
## and `fill` work; killed humans leave corpses (meat) and give XP; far away
## they are folded back into the counts, and the dead stay dead on return.
## See docs/design/humans.md, "Garrison".
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []


func timeout_seconds() -> float:
	return 120.0


func _live(site: CastleSite) -> Array[Creature]:
	var out: Array[Creature] = []
	for c: Creature in main().session.fauna.sim.creatures.values():
		if c.castle == site.id and c.def is HumanDef:
			out.append(c)
	return out


func run() -> void:
	var w := world()
	var d := dragon()
	DebugConsole.execute("grow adult")
	DebugConsole.execute("garrison on")
	var site := w.castle_sites().nearest(d.global_position, 6000.0)
	check(site != null, "A castle nearby")
	if site == null:
		return
	note("site", site.describe())
	var near := site.centre + Vector3(300.0, 0.0, 0.0)
	DebugConsole.execute("tp %f %f" % [near.x, near.z])
	await wait_for_landing(30.0)  # may land in water: the distance is what counts
	await wait_seconds(1.5)
	var g := CastleGarrison.of(site)
	var expected := 0
	for role in g.roles():
		if HumanDef.by_id(role) != null:
			expected += g.count(role)
	var men := _live(site)
	note("garrison", DebugConsole.execute("garrison %s" % site.id))
	check(men.size() == expected, "The castle's garrison is there (%d of %d)" % [men.size(), expected])
	var on_walls := 0
	for c in men:
		if c.position.y > site.base + 1.0 and c.mount_id == 0:
			on_walls += 1  # (riders sit high in the saddle)
		check(site.covers(c.position.x, c.position.z), "%s is in the castle" % c.describe())
	check(on_walls == g.count(&"archer"), "The archers stand on the walls (%d)" % on_walls)

	DebugConsole.execute("garrison empty %s" % site.id)
	await wait_seconds(1.5)
	check(_live(site).is_empty(), "`garrison empty` clears it, and nobody comes back")
	DebugConsole.execute("garrison fill %s" % site.id)
	await wait_seconds(1.5)
	check(_live(site).size() == expected, "`garrison fill` brings them back (%d)" % _live(site).size())

	# Death: two footmen killed by the dragon leave corpses and give XP.
	var session := main().session
	var footman := HumanDef.by_id(&"footman")
	var victims: Array[Creature] = []
	for c in _live(site):
		if c.def == footman and victims.size() < 2:
			victims.append(c)
	check(victims.size() == 2, "Two footmen to kill")
	var xp0 := d.experience.xp
	var want_xp := 0.0
	for c in victims:
		want_xp += LevelRules.creature_kill_xp(c.def, false)
		var corpse_before := session.fauna.last_corpse
		session.fauna.damage(c.id, 10000.0, -d.net_id)
		check(not session.fauna.sim.creatures.has(c.id), "%s is dead" % c.def.id)
		var corpse := session.fauna.last_corpse
		check(corpse != null and corpse != corpse_before and corpse.fauna == &"footman" and corpse.is_corpse(), "It leaves a corpse")
		if corpse != null:
			check(corpse.def.id == footman.meat_food and corpse.total_food() > 1.0, "The corpse is food (%s, %.0f)" % [corpse.def.id, corpse.total_food()])
	await wait_seconds(0.5)
	note("kill_xp", [d.experience.xp - xp0, want_xp])
	check(absf(d.experience.xp - xp0 - want_xp) < 0.01, "The kills give %.1f XP (got %.1f)" % [want_xp, d.experience.xp - xp0])
	check(want_xp > 2.0 * LevelRules.kill_xp(footman.mass), "A human is worth more than an animal of its mass")
	var g_live := session.fauna.garrisons.garrison_of(site)
	check(g_live.count(&"footman") == g.count(&"footman") - 2, "The count drops by two (%s)" % DebugConsole.execute("garrison %s" % site.id))

	var far := site.centre + Vector3(1200.0, 0.0, 0.0)
	DebugConsole.execute("tp %f %f" % [far.x, far.z])
	await wait_seconds(2.0)
	check(_live(site).is_empty(), "1.2 km away the garrison is folded back")
	note("after", DebugConsole.execute("garrison %s" % site.id))
	check(session.fauna.garrisons.garrison_of(site).total() == g.total() - 2, "Its counts are kept")

	# Back again: the dead stay dead.
	DebugConsole.execute("tp %f %f" % [near.x, near.z])
	await wait_seconds(2.0)
	note("back", DebugConsole.execute("garrison %s" % site.id))
	check(_live(site).size() == expected - 2, "Back near, the dead stay dead (%d of %d about)" % [_live(site).size(), expected])

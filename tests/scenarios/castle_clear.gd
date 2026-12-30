extends Scenario
## Phase 20 task 3: a cleared castle. An adult near the nearest castle
## kills its garrison: one man left holds it; the last one dead (`castle
## clear`) clears it for good: XP for it, a HUD message, the stable's
## horses run off wild. Away and back: nobody comes; saved and loaded: still
## cleared. Then regrowth (task 4): `garrison fill`, kill all but two: a
## day of the world clock brings one back (one group of 4 survives), the
## console `castle regrow` more, knights last; a cleared castle never.
## See docs/design/castles.md, "Phase 20 addendum".
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []


func timeout_seconds() -> float:
	return 150.0


func _men(site: CastleSite) -> Array[Creature]:
	var out: Array[Creature] = []
	for c: Creature in main().session.fauna.sim.creatures.values():
		if c.castle == site.id and c.def is HumanDef:
			out.append(c)
	return out


func run() -> void:
	var w := world()
	var d := dragon()
	var fauna := main().session.fauna
	DebugConsole.execute("grow adult")
	DebugConsole.execute("garrison on")
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	var site := w.castle_sites().nearest(d.global_position, CastleCommands.LOOK)
	check(site != null, "A castle nearby")
	if site == null:
		return
	note("site", site.describe())
	var near := site.centre + Vector3(250.0, 0.0, 0.0)
	DebugConsole.execute("tp %f %f" % [near.x, near.z])
	await wait_for_landing(30.0)
	await wait_seconds(1.5)
	fauna.paused = true  # the garrison stands still (the kills are by command)
	var g := fauna.garrisons.garrison_of(site)
	var men := _men(site)
	note("garrison", g.describe())
	check(men.size() > 1 and men.size() == g.humans_left(), "The garrison is there (%d)" % men.size())
	var horses := 0
	for c: Creature in fauna.sim.creatures.values():
		if c.castle == site.id and c.def.id == CastleGarrison.HORSE:
			horses += 1
	check(horses > 0, "Horses in the stable (or ridden): %d" % horses)

	# All but one: still held, nothing said.
	var xp0 := d.experience.xp
	var want := 0.0
	for c in men.slice(1):
		want += LevelRules.creature_kill_xp(c.def, false)
		fauna.damage(c.id, 1.0e6, -d.net_id)
	check(not g.is_cleared(), "One man left holds it")
	check(absf(d.experience.xp - xp0 - want) < 0.01, "Only the kills' XP so far (%.1f)" % (d.experience.xp - xp0))

	# The last one (by the console): cleared.
	var last := men[0]
	want += LevelRules.creature_kill_xp(last.def, false)
	var said := DebugConsole.execute("castle clear")
	note("castle_clear", said)
	check(g.cleared, "The last one dead: cleared")
	var bonus := site.def.clear_xp * main().session.settings.xp_gain
	note("xp", [d.experience.xp - xp0, want, bonus])
	check(site.def.clear_xp > 0.0 and absf(d.experience.xp - xp0 - want - bonus) < 0.01,
			"Clearing gives %.0f XP on top of the kills (got %.1f)" % [bonus, d.experience.xp - xp0 - want])
	var msg := "\n".join(main().session.nesting.current_message())
	note("message", msg)
	check(msg.contains("cleared") and msg.contains("ruin"), "A message says so")
	var wild := 0
	for c: Creature in fauna.sim.creatures.values():
		if c.def.id == CastleGarrison.HORSE and c.castle == site.id:
			check(false, "%s is still the castle's" % c.describe())
		elif c.def.id == CastleGarrison.HORSE:
			wild += 1
	check(g.count(CastleGarrison.HORSE) == 0, "The stable is empty")
	note("wild_horses", wild)
	note("garrison_after", DebugConsole.execute("garrison %s" % site.id))

	# Away and back: nobody comes.
	fauna.paused = false
	var far := site.centre + Vector3(1500.0, 0.0, 0.0)
	DebugConsole.execute("tp %f %f" % [far.x, far.z])
	await wait_seconds(1.5)
	DebugConsole.execute("tp %f %f" % [near.x, near.z])
	await wait_seconds(2.0)
	check(_men(site).is_empty(), "Back again: the castle is empty")
	check(g.cleared and g.humans_left() == 0, "and still cleared")

	# Saved and loaded (castles.json): still cleared.
	var text := JSON.stringify(fauna.garrisons.to_save())
	note("castles_json", text)
	var other := GarrisonService.new(FaunaSim.new(null), w.castle_sites())
	other.from_save(JSON.parse_string(text))
	var g2 := other.garrison_of(site)
	check(g2.cleared and g2.humans_left() == 0, "After a load it is still a ruin")

	check(DebugConsole.execute("castle regrow 5").contains("ruin"), "A cleared castle does not regrow")
	check(g.humans_left() == 0, "nobody came back")

	# Regrowth: held again with two survivors (one group: one a day).
	DebugConsole.execute("garrison fill")
	await wait_seconds(2.0)
	fauna.paused = true
	men = _men(site)
	check(men.size() == g.humans_left() and men.size() > 2, "Filled again (%d)" % men.size())
	# Knights die first here, so they are what is missing at the end.
	men.sort_custom(func(a: Creature, b: Creature) -> bool:
		return (a.def as HumanDef).regrow_rank > (b.def as HumanDef).regrow_rank)
	var lost := men.size() - 2
	for c in men.slice(0, lost):
		fauna.damage(c.id, 1.0e6, -d.net_id)
	check(not g.is_cleared() and g.humans_left() == 2 and g.groups() == 1, "Two left: one group")
	fauna.paused = false
	var clock := w.clock
	var scale := clock.time_scale
	# A day of the world clock in ~6 s.
	clock.time_scale = clock.day_length / 6.0
	var t := 0.0
	while g.humans_left() < 3 and t < 15.0:
		await wait_seconds(0.5)
		t += 0.5
	clock.time_scale = scale
	note("clock_regrow_s", t)
	check(g.humans_left() == 3, "A day later one is back (%.1f s at %.0fx)" % [t, clock.day_length / 6.0])
	check(t >= 3.0, "not sooner than most of a day")
	await wait_seconds(1.5)
	check(_men(site).size() == 3, "and stands in the castle (%d live)" % _men(site).size())
	var said2 := DebugConsole.execute("castle regrow 1.0")
	note("castle_regrow", said2)
	check(g.humans_left() == 4, "the console regrows a day: one more (%d)" % g.humans_left())
	DebugConsole.execute("castle regrow 30")
	check(not g.regrowing() and g.humans_left() == lost + 2, "Back to full in time")
	var knight_full := int(g.full.get(&"knight", 0))
	check(knight_full == 0 or g.count(&"knight") == knight_full, "knights too")
	note("garrison_regrown", g.describe())

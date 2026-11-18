extends Scenario
## Phase 20 task 3: a cleared castle. An adult near the nearest castle
## kills its garrison: one man left holds it; the last one dead (`castle
## clear`) clears it for good: XP for it, a HUD message, the stable's
## horses run off wild. Away and back: nobody comes; saved and loaded: still
## cleared. (Task 4 adds regrowth at a castle with survivors.)
## See docs/design/castles.md, "Phase 20 addendum".


func timeout_seconds() -> float:
	return 120.0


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

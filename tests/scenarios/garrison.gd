extends Scenario
## Phase 16 task 3: castles' garrisons. Near a castle its humans are there
## (footmen in the courtyard, archers on the walls); `garrison empty` and
## `fill` work; far away they are folded back into the counts.
## See docs/design/humans.md, "Garrison".


func timeout_seconds() -> float:
	return 120.0


func _live(site: CastleSite) -> Array[Creature]:
	var out: Array[Creature] = []
	for c: Creature in main().session.fauna.sim.creatures.values():
		if c.castle == site.id:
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
		if c.position.y > site.base + 1.0:
			on_walls += 1
		check(site.covers(c.position.x, c.position.z), "%s is in the castle" % c.describe())
	check(on_walls == g.count(&"archer"), "The archers stand on the walls (%d)" % on_walls)

	DebugConsole.execute("garrison empty %s" % site.id)
	await wait_seconds(1.5)
	check(_live(site).is_empty(), "`garrison empty` clears it, and nobody comes back")
	DebugConsole.execute("garrison fill %s" % site.id)
	await wait_seconds(1.5)
	check(_live(site).size() == expected, "`garrison fill` brings them back (%d)" % _live(site).size())

	var far := site.centre + Vector3(1200.0, 0.0, 0.0)
	DebugConsole.execute("tp %f %f" % [far.x, far.z])
	await wait_seconds(2.0)
	check(_live(site).is_empty(), "1.2 km away the garrison is folded back")
	note("after", DebugConsole.execute("garrison %s" % site.id))
	check(main().session.fauna.garrisons.garrison_of(site).total() == g.total(), "Its counts are kept")

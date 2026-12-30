extends Scenario
## Phase 28 task 4: farms refill the fort (seed 1). An adult kills the
## fort's whole garrison: the fort is empty, not cleared (a message says its
## farms will send new soldiers). A day of the world clock with the dragon
## near: a recruit walks up the road from the farm (screenshot
## `recruit_road`) and joins the garrison; the console (`farm regrow`,
## `castle levy`) brings more. Then the soldiers die again and the farm's
## farmers too: a ruin for good, with XP. See docs/design/farms.md,
## "Phase 28".
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []


func timeout_seconds() -> float:
	return 300.0


func wants_farms() -> bool:
	return true


func run() -> void:
	var w := world()
	var s := main().session
	var fauna := s.fauna
	var gs := fauna.garrisons
	DebugConsole.execute("grow adult")
	DebugConsole.execute("garrison on")
	DebugConsole.execute("time 8")
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	var farm := w.farm_sites().nearest(dragon().global_position, FarmCommands.LOOK)
	check(farm != null, "A farm near the start")
	if farm == null:
		return
	var site := w.castle_sites().by_id(farm.castle_id)
	var farms := w.farm_sites().farms_of(site)
	note("castle", site.describe())
	note("farms", farms.size())
	# Stand on the far side of the castle from its farm, near enough that
	# its people are live and recruits walk.
	var away := (site.centre - farm.centre).normalized()
	var near := site.centre + away * 250.0
	_put(near)
	await wait_for_landing(30.0)
	await wait_seconds(2.0)
	note("dragon_from_castle", CastleSites.flat(dragon().global_position, site.centre))
	var g := gs.garrison_of(site)
	var full := g.humans_left()
	note("garrison", g.describe())
	check(full > 0 and not gs.live_of(site.id).is_empty(), "The fort is manned (%d)" % full)

	# Every soldier dies: empty, not cleared.
	fauna.paused = true
	var d := dragon()
	gs.drop_unspawned(site)
	for cid: int in gs.live_of(site.id).keys():
		var c := fauna.sim.get_creature(cid)
		if c != null and c.def is HumanDef:
			fauna.damage(cid, 1.0e6, -d.net_id)
	fauna.paused = false
	await wait_seconds(1.5)
	check(g.humans_left() == 0, "Every soldier is dead (%d left)" % g.humans_left())
	check(g.is_empty() and not g.cleared, "The fort is empty, not a ruin (%s)" % g.state_name())
	var msg := "\n".join(s.nesting.current_message())
	note("message", msg)
	check(msg.contains("farms will send"), "A message says its farms will send new ones")
	var levy := DebugConsole.execute("castle levy %s" % site.id)
	note("levy_empty", levy)
	check(levy.contains("empty") and levy.contains("next a footman"), "`castle levy` shows it empty, a footman next")
	check(SallyRules.size(g, site.def) == 0, "An empty fort sends no sally")

	# A day of the world clock: a recruit walks up the road.
	var clock := w.clock
	var scale := clock.time_scale
	clock.time_scale = clock.day_length / 8.0  # a day in ~8 s
	var t := 0.0
	while t < 20.0 and gs.recruits.is_empty() and g.humans_left() == 0:
		await wait_seconds(0.5)
		t += 0.5
	clock.time_scale = scale
	note("levy_s", t)
	check(not gs.recruits.is_empty(), "A day later a recruit walks from the farm (%.1f s)" % t)
	if gs.recruits.is_empty():
		return
	var cid: int = gs.recruits.keys()[0]
	var r := fauna.sim.get_creature(cid)
	var line: PackedVector3Array = fauna.farm_road(farm.id)
	check(r != null and RoadFollow.is_on_trip(r), "on the farm's road")
	check(r != null and CastleSites.flat(r.position, line[0]) < 20.0, "from the farm's end")
	if not is_headless() and r != null:
		await wait_seconds(4.0)
		var cam := camera()
		var side := (line[line.size() - 1] - line[0]).normalized().cross(Vector3.UP)
		cam.global_position = r.position + side * 10.0 + Vector3.UP * 5.0
		cam.aim_at(r.position + Vector3.UP)
		await wait_seconds(1.5)
	t = 0.0
	while t < 200.0 and gs.recruits.has(cid):
		await wait_seconds(1.0)
		t += 1.0
		if int(t) % 20 == 0:
			note("recruit_%d" % int(t), _where(fauna.sim.get_creature(cid), site))
	note("walk_s", t)
	check(not gs.recruits.has(cid) and fauna.sim.get_creature(cid) != null, "It reaches the fort (%.0f s)" % t)
	check(g.humans_left() >= 1 and g.is_held(), "and joins: the fort is held again (%d)" % g.humans_left())
	check(gs.live_of(site.id).has(cid), "a live one of the garrison")
	var rc := fauna.sim.get_creature(cid)
	check(rc != null and site.covers(rc.home.x, rc.home.z), "with a courtyard spot as home")

	# The console: more days.
	var said := DebugConsole.execute("farm regrow 2 %s" % farm.id)
	note("farm_regrow", said)
	check(said.contains(String(site.id)), "`farm regrow` runs the fort's levy")
	note("levy_held", DebugConsole.execute("castle levy %s" % site.id))
	t = 0.0
	while t < 200.0 and not gs.pending_of(site.id).is_empty():
		await wait_seconds(1.0)
		t += 1.0
	var have := g.humans_left()
	note("after_regrow", g.describe())
	check(have >= 3, "Two days more bring more (%d)" % have)

	# Kill them again, then the farmers: a ruin for good with XP.
	fauna.paused = true
	for id: int in gs.live_of(site.id).keys():
		var c := fauna.sim.get_creature(id)
		if c != null and c.def is HumanDef:
			fauna.damage(id, 1.0e6, -d.net_id)
	gs.drop_unspawned(site)
	fauna.paused = false
	await wait_seconds(1.5)
	check(g.is_empty(), "Empty again (%s)" % g.state_name())
	var xp0 := d.experience.xp
	var fw := fauna.farm_work
	for f in farms:
		for fid: int in fw.live_of(f.id).keys():
			fauna.damage(fid, 1.0e6, -d.net_id)
	fw.empty_farms_of(site)
	await wait_seconds(1.5)
	check(g.cleared, "No farmer left: a ruin for good")
	var bonus := site.def.clear_xp * s.settings.xp_gain
	note("xp", [d.experience.xp - xp0, bonus])
	check(d.experience.xp - xp0 >= bonus - 0.01, "XP for clearing it (%.1f, %.0f at least)" % [d.experience.xp - xp0, bonus])
	msg = "\n".join(s.nesting.current_message())
	note("message_cleared", msg)
	check(msg.contains("ruin"), "A message says so")
	said = DebugConsole.execute("farm regrow 5 %s" % farm.id)
	note("farm_regrow_ruin", said)
	check(g.humans_left() == 0 and gs.recruits.is_empty(), "A ruin gets nobody back")


func _where(c: Creature, site: CastleSite) -> String:
	if c == null:
		return "gone"
	return "%s at %s, %.0f m from the castle, road %d/%d, want %.1f, blocked %s, target %d" % [c.state_name(), c.position,
			CastleSites.flat(c.position, site.centre), c.road_at, c.road.size(), c.want_speed, c.blocked, c.target]


## Puts the dragon on the ground at `p` (`tp` drops it 30 m up and an adult
## glides off far).
func _put(p: Vector3) -> void:
	var w := world()
	main().session.teleport_local(Vector3(p.x, maxf(w.shape.height_at(p.x, p.z), TerrainShape.SEA_LEVEL) + 1.0, p.z))

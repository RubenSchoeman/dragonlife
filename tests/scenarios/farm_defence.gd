extends Scenario
## Phase 28 task 4: defending the fort's farm (seed 1). An adult lands on
## the fields; a farmer runs and the farm's alarm brings a sally from the
## fort down the road (screenshot `sally_road`); the dragon flies off; once
## the farm is calm the sally turns home and marches back into the
## courtyard. Then the house is broken: a farmer seeing the dragon runs to
## the fort by road. See docs/design/farms.md, "Phase 28".
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []


func timeout_seconds() -> float:
	return 360.0


func wants_farms() -> bool:
	return true


func run() -> void:
	var w := world()
	var s := main().session
	var fauna := s.fauna
	DebugConsole.execute("grow adult")
	DebugConsole.execute("garrison on")
	DebugConsole.execute("time 7.5")
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	var site := w.farm_sites().nearest(dragon().global_position, FarmCommands.LOOK)
	check(site != null, "A farm near the start")
	if site == null:
		return
	var castle := w.castle_sites().by_id(site.castle_id)
	note("site", site.describe())
	var line: PackedVector3Array = fauna.farm_road(site.id)
	check(line.size() >= 2, "The farm has a road to %s (%d points)" % [site.castle_id, line.size()])

	# Off out of the farmers' sight until they are out and the fort is manned.
	var away := (site.centre - castle.centre).normalized()
	var off := site.centre + away * 220.0
	_put(off)
	await wait_for_landing(20.0)
	var t := 0.0
	while t < 90.0 and (_farmers(site).is_empty() or fauna.garrisons.live_of(castle.id).is_empty()):
		await wait_seconds(1.0)
		t += 1.0
	check(not _farmers(site).is_empty(), "Farmers are out (%d after %.0f s)" % [_farmers(site).size(), t])
	check(not fauna.garrisons.live_of(castle.id).is_empty(), "The fort is manned (%d live)" % fauna.garrisons.live_of(castle.id).size())
	var garrison := fauna.garrisons.garrison_of(castle)
	var want := SallyRules.size(garrison, castle.def)
	note("sally_size", want)

	# The dragon lands on the fields: a farmer runs, the alarm sends a sally.
	var mid := Vector3.ZERO
	for p in site.plots:
		mid += p.centre
	mid /= maxf(site.plots.size(), 1)
	# Counted before the landing: while the dragon lands they may all be
	# inside already (gone from the farm's live farmers), which is running.
	var before := _farmers(site).size()
	s.teleport_local(Vector3(mid.x, w.shape.height_at(mid.x, mid.z) + 1.0, mid.z))
	check(await wait_for_landing(20.0), "Lands on the fields")
	var sallies := fauna.sallies
	var fled := false
	t = 0.0
	while t < 20.0 and sallies.sally_of(site.id).is_empty():
		await wait_seconds(0.25)
		t += 0.25
		for c in _farmers(site):
			fled = fled or c.state == Creature.State.FLEE
	var p := sallies.sally_of(site.id)
	note("alarm_s", t)
	for c in _farmers(site):
		fled = fled or c.state == Creature.State.FLEE or c.job in [FarmerBrain.HIDE, FarmerBrain.ROAD]
	check(fled or _farmers(site).size() < before, "A farmer runs from the dragon (%d of %d out)" % [_farmers(site).size(), before])
	check(not p.is_empty(), "The alarm sends a sally (%.1f s)" % t)
	if p.is_empty():
		return
	check(int(p["size"]) == want, "%d of the fort's men go (%d)" % [want, int(p["size"])])
	await wait_seconds(3.0)
	var members := _members(p)
	var on_road := 0
	for c in members:
		if c.road.size() >= 2 or _near_line(c.position, line) <= 6.0:
			on_road += 1
	check(on_road == members.size() and members.size() > 0, "They march down the road (%d of %d)" % [on_road, members.size()])
	note("sally", sallies.describe(site.id))
	if not is_headless() and not members.is_empty():
		var lead := members[0]
		var cam := camera()
		var side := (line[line.size() - 1] - line[0]).normalized().cross(Vector3.UP)
		cam.global_position = lead.position + side * 14.0 + Vector3.UP * 8.0
		cam.aim_at(lead.position + Vector3.UP)
		await wait_seconds(1.5)

	# They reach the farm; the dragon flies off (out of the farm's area,
	# still near enough that they are not folded). Moved off, or the sally
	# fights it on the fields and never gets to the farm's ramp.
	_put(site.centre + away * (SallyRules.AREA + 20.0))
	t = 0.0
	while t < 120.0 and p["at_farm"] == INF:
		dragon().vitals.health.fill()
		await wait_seconds(0.5)
		t += 0.5
	check(p["at_farm"] != INF, "The sally reaches the farm (%.0f s)" % t)
	note("march_s", t)
	var far := site.centre + away * 400.0
	var gone_at := s.server_seconds()
	_put(far)
	await wait_for_landing(20.0)
	while s.server_seconds() - gone_at < 80.0 and not p["home"]:
		await wait_seconds(0.5)
	t = s.server_seconds() - gone_at
	note("why_home", p["why"])
	check(p["home"], "Calm at the farm: the sally turns home (%.0f s, %s)" % [t, p["why"]])
	check(t >= SallyRules.CALM - 2.0, "not before %.0f s of calm" % SallyRules.CALM)
	var back_ids := (p["members"] as Array).duplicate()
	var ended0 := sallies.ended
	t = 0.0
	while t < 150.0 and not sallies.sally_of(site.id).is_empty():
		await wait_seconds(1.0)
		t += 1.0
	note("home_s", t)
	check(sallies.sally_of(site.id).is_empty() and sallies.ended == ended0 + 1, "The sally is over (%.0f s)" % t)
	var inside := 0
	var live := fauna.garrisons.live_of(castle.id)
	for cid: int in back_ids:
		var c := fauna.sim.get_creature(cid)
		if c != null and live.has(cid) and castle.covers(c.position.x, c.position.z) and c.raid == 0:
			inside += 1
	check(inside == back_ids.size() and inside > 0, "All back in the courtyard (%d of %d)" % [inside, back_ids.size()])
	note("garrison", garrison.describe())

	# The house broken: a farmer by the yard runs to the fort by road.
	note("break", DebugConsole.execute("farm break house %s" % site.id))
	check(site.broken.has(site.layout().house.index), "The house is broken")
	var work := fauna.farm_work.work_of(site)
	work.hide_until = 0.0
	t = 0.0
	while t < 60.0 and _farmers(site).is_empty():
		await wait_seconds(1.0)
		t += 1.0
	check(not _farmers(site).is_empty(), "Farmers out again (%.0f s)" % t)
	var foot := line[0]
	s.teleport_local(Vector3(foot.x, w.shape.height_at(foot.x, foot.z) + 1.0, foot.z) - away * 4.0)
	await wait_for_landing(20.0)
	var runner: Creature = null
	t = 0.0
	while t < 20.0 and runner == null:
		await wait_seconds(0.25)
		t += 0.25
		for c in _farmers(site):
			if c.job == FarmerBrain.ROAD:
				runner = c
	check(runner != null, "With the house broken a farmer runs for the fort by road (%.1f s)" % t)
	if runner == null:
		for c in _farmers(site):
			note("farmer_%d" % c.id, "%s %s at %s" % [c.state_name(), c.job, site.to_local(c.position)])
		return
	var rid := runner.id
	# Out of its way so it can run on.
	_put(far)
	t = 0.0
	while t < 120.0 and fauna.sim.get_creature(rid) != null:
		await wait_seconds(1.0)
		t += 1.0
		var rc := fauna.sim.get_creature(rid)
		if rc != null and int(t) % 15 == 0:
			note("runner_%d" % int(t), "%s %s at %s, %.0f m from the fort, road %d/%d way %d/%d want %.1f" % [rc.state_name(), rc.job, rc.position,
					CastleSites.flat(rc.position, castle.centre), rc.road_at, rc.road.size(), rc.way_at, rc.way.size(), rc.want_speed])
	note("runner_s", t)
	check(fauna.sim.get_creature(rid) == null, "It reaches the fort and goes in (%.0f s)" % t)
	check(work.farmers_left > 0, "It is not lost (%d farmers left)" % work.farmers_left)


func _farmers(site: FarmSite) -> Array[Creature]:
	var out: Array[Creature] = []
	var fauna := main().session.fauna
	for cid: int in fauna.farm_work.live_of(site.id):
		var c := fauna.sim.get_creature(cid)
		if c != null:
			out.append(c)
	return out


func _members(p: Dictionary) -> Array[Creature]:
	var out: Array[Creature] = []
	for cid: int in p["members"]:
		var c := main().session.fauna.sim.get_creature(cid)
		if c != null:
			out.append(c)
	return out


## Flat distance from `at` to polyline `line`.
static func _near_line(at: Vector3, line: PackedVector3Array) -> float:
	var best := INF
	var q := Vector2(at.x, at.z)
	for i in line.size() - 1:
		var a := Vector2(line[i].x, line[i].z)
		var b := Vector2(line[i + 1].x, line[i + 1].z)
		best = minf(best, Geometry2D.get_closest_point_to_segment(q, a, b).distance_to(q))
	return best


## Puts the dragon on the ground at `p` (`tp` drops it 30 m up and an adult
## glides off far).
func _put(p: Vector3) -> void:
	var w := world()
	main().session.teleport_local(Vector3(p.x, maxf(w.shape.height_at(p.x, p.z), TerrainShape.SEA_LEVEL) + 1.0, p.z))

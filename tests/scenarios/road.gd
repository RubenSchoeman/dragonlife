extends Scenario
## Phase 24: roads. The nearest castle's road to its first farm and one of
## its castle roads: `roads` lists them, `road info` describes them;
## neither climbs a cliff nor runs into water; no plant stands on them;
## `tproad` puts the dragon on one, where it stands on the ground; with a
## renderer the ribbons are drawn (screenshots). A footman sent running
## down the farm road (`road walk`) keeps to it and stops at the farm's
## gate; a walker goes road_speed × its walk on it.
## See docs/design/farms.md, "As built — Phase 24".
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []


func timeout_seconds() -> float:
	return 240.0


func run() -> void:
	var w := world()
	var d := dragon()
	var net := w.road_net()
	var fort := w.castle_sites().nearest(d.global_position, CastleCommands.LOOK)
	check(fort != null, "A castle nearby")
	if fort == null:
		return
	var farm := w.farm_sites().farms_of(fort)[0] if not w.farm_sites().farms_of(fort).is_empty() else null
	check(farm != null, "The fort has a farm")
	if farm == null:
		return
	var road := net.road_of_farm(farm)
	net.route_of(road)
	check(road.has_way(), "Its farm road has a way: %s" % road.describe())
	var castle_road: RoadEdge = null
	# The fort's own castle roads all cross the sea (no bridges): the
	# nearest castle road with a way.
	for c in w.castle_sites().near(fort.centre, 3000.0):
		for r in net.castle_roads_of(c):
			net.route_of(r)
			if r.has_way():
				castle_road = r
				break
		if castle_road != null:
			break
	check(castle_road != null, "A castle road with a way near the fort")
	note("farm_road", road.describe())
	note("castle_road", castle_road.describe() if castle_road != null else "")

	DebugConsole.execute("tpfarm %s gate" % farm.id)
	check(await wait_for_landing(30.0), "Lands by the farm's gate")
	var listed := DebugConsole.execute("roads 600")
	note("roads", listed)
	check(listed.contains(String(road.id)), "`roads` lists the farm road")
	var info := DebugConsole.execute("road info %s" % road.id)
	note("info", info)
	check(info.contains("steepest"), "`road info` measures it")

	for r: RoadEdge in [road, castle_road]:
		if r == null:
			continue
		var m := RoadCommands.measure(w.shape, r.drawn_line())
		note("measure_%s" % r.kind, m)
		check(m.slope < 1.0, "%s road never climbs a cliff (steepest %.0f %%)" % [r.kind, m.slope * 100.0])
		check(m.lowest > -RoadRoute.WADE, "%s road never runs into water (lowest %.1f m)" % [r.kind, m.lowest])
		check(_plants_on(w, r) == 0, "No plant on the %s road" % r.kind)

	# On the road: the dragon stands on the ground there.
	var said := DebugConsole.execute("tproad %s middle" % road.id)
	note("tproad", said)
	await wait_seconds(0.5)
	check(await wait_for_landing(20.0), "Lands on the road")
	var off := RoadNet.distance_to_line(road.drawn_line(), d.global_position)
	var ground := w.shape.height_at(d.global_position.x, d.global_position.z)
	check(off < road.width() * 0.5 + 0.5, "Stands on the road (%.2f m off its line)" % off)
	check(absf(d.global_position.y - ground) < 1.0, "On the ground (%.2f, ground %.2f)" % [d.global_position.y, ground])

	if not is_headless():
		await _shots(w, road, castle_road)
		d = dragon()

	# A footman runs the farm road (the dragon well away, out of its sight).
	var away := road.a_point.lerp(road.b_point, 0.5) + (road.b_point - road.a_point).normalized().cross(Vector3.UP) * 220.0
	DebugConsole.execute("tp %f %f" % [away.x, away.z])
	await wait_seconds(1.0)
	var fauna := main().session.fauna
	var sent := DebugConsole.execute("road walk footman run %s" % road.id)
	note("walk", sent)
	var runner := _newest(fauna)
	check(runner != null and RoadFollow.is_on_trip(runner), "`road walk` sends a footman along it")
	if runner == null:
		return
	var line := runner.road
	var length := RoadFollow.left_along(line, 0, 0.0)
	var end := line[line.size() - 1]
	var worst := 0.0
	var t := 0.0
	var joined := false
	while t < 60.0 and RoadFollow.is_on_trip(runner):
		await wait_seconds(0.2)
		t += 0.2
		var o := RoadNet.distance_to_line(line, runner.position)
		joined = joined or o < 1.0
		if joined:
			worst = maxf(worst, o)
	note("run", {"length": length, "seconds": t, "worst": worst})
	check(not RoadFollow.is_on_trip(runner), "It reaches the road's end (%.0f m in %.0f s)" % [length, t])
	check(t < length / (runner.def.run_speed * (runner.def as HumanDef).road_speed) * 1.6 + 3.0, "At a run on the road (%.0f s)" % t)
	check(worst < road.width() * 0.5 + RoadFollow.MARGIN, "It kept to the road (worst %.2f m off)" % worst)
	check(Vector2(runner.position.x - end.x, runner.position.z - end.z).length() < RoadFollow.ARRIVED + 1.0, "It stops at the end, by the gate")
	check(runner.home == end, "And stays round there")

	# A walker, back the other way: road_speed × its walk.
	DebugConsole.execute("road walk footman %s" % road.id)
	var walker := _newest(fauna)
	check(walker != null and walker != runner and RoadFollow.is_on_trip(walker), "A walker sets off")
	if walker == null or walker == runner:
		return
	await wait_seconds(3.0)  # to get going
	var at := RoadFollow.nearest(walker.road, walker.position, 0)
	var from := RoadFollow.left_along(walker.road, int(at.x), at.y)
	await wait_seconds(10.0)
	at = RoadFollow.nearest(walker.road, walker.position, 0)
	var pace := (from - RoadFollow.left_along(walker.road, int(at.x), at.y)) / 10.0
	var want := walker.def.walk_speed * (walker.def as HumanDef).road_speed
	note("walk_pace", pace)
	check(pace > want * 0.85 and pace < want * 1.1, "It walks %.2f m/s along the road (%.2f wanted)" % [pace, want])


## Plants with a size on the road's ribbon (its width and verges).
func _plants_on(w: World, r: RoadEdge) -> int:
	var line := r.drawn_line()
	var cells := {}
	for p in line:
		cells[FloraScatter.cell_of(p.x, p.z)] = p
	var on := 0
	for cell: Vector2i in cells:
		var p: Vector3 = cells[cell]
		var plants := w.flora_in_cell_at(p.x, p.z)
		for id: StringName in plants:
			var arr: PackedFloat32Array = plants[id]
			for i in range(0, arr.size(), FloraScatter.STRIDE):
				if arr[i + 4] > 0.0 and RoadNet.distance_to_line(line, Vector3(arr[i], 0.0, arr[i + 2])) < r.width() * 0.5 + RoadMeshes.VERGE:
					on += 1
	return on


## The newest creature (the last one spawned).
func _newest(fauna: FaunaService) -> Creature:
	var best: Creature = null
	for c: Creature in fauna.sim.creatures.values():
		if best == null or c.id > best.id:
			best = c
	return best


## Screenshots: along the farm road from the fort's gate, over it, and
## along the castle road.
func _shots(w: World, road: RoadEdge, castle_road: RoadEdge) -> void:
	var cam := camera()
	var views := [[road, 0.0, "farm_road"], [road, 0.55, "farm_road_mid"]]
	if castle_road != null:
		views.append([castle_road, 0.3, "castle_road"])
	for v: Array in views:
		var r: RoadEdge = v[0]
		var p := RoadCommands.place_of(r, v[1])
		var q := RoadCommands.place_of(r, minf(v[1] + 0.25, 1.0))
		var back := (p - q)
		back.y = 0.0
		cam.global_position = p + back.normalized() * 15.0 + Vector3.UP * 14.0
		cam.aim_at(q)
		await wait_seconds(5.0)
		var view := w.road_layer.view_of(r.id)
		check(view != null and view.built_count() > 0, "%s is drawn (%d pieces)" % [v[2], view.built_count() if view != null else 0])

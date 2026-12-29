extends Scenario
## Phase 26: crops and farmers at the fort's farm (seed 1). Part 1 (task
## 2): the farm's plots are drawn as plants by their stage. Part 2 (task
## 3): its farmers come out of the house by day and work the fields.
## Part 3 (task 4): the console; a dragon eats a ripe wheat plot down to
## stubble; away 2 km and a day on, the fields moved on as worked out; at
## night the farmers go in. See docs/design/farms.md, "Phase 26".
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []


func timeout_seconds() -> float:
	return 240.0


func wants_farms() -> bool:
	return true


func run() -> void:
	var w := world()
	var d := dragon()
	var site := w.farm_sites().nearest(d.global_position, FarmCommands.LOOK)
	check(site != null, "A farm near the start")
	if site == null:
		return
	note("site", site.describe())
	var fw := main().session.fauna.farm_work
	var work := fw.work_of(site)
	check(work.plots.size() == site.plots.size() and work.plots.size() > 0, "Its plots have states (%d)" % work.plots.size())
	note("fields_start", work.describe())

	# Part 1: every stage drawn, one crop each.
	var crops := [&"wheat", &"cabbage", &"carrot", &"barley", &"turnip"]
	var now := ProduceRules.hours_of(w.clock)
	for i in work.plots.size():
		work.set_plot(i, i % (FieldRules.RIPE + 1), crops[i % crops.size()], now)
	DebugConsole.execute("tpfarm %s gate" % site.id)
	check(await wait_for_landing(20.0), "Lands by the gate")
	await wait_seconds(1.0)
	var view := w.farm_layer.view_of(site.id)
	if not is_headless():
		check(view != null and view.fields != null, "The fields are drawn")
		if view != null and view.fields != null:
			note("field_layers", view.fields.layer_count())
			check(view.fields.layer_count() >= 4, "A layer per crop and stage (%d)" % view.fields.layer_count())
			check(view.fields.shown_key == work.look_key(), "They show the farm's plots")
		var cam := camera()
		var mid := Vector3.ZERO
		for p in site.plots:
			mid += p.centre
		mid /= site.plots.size()
		for i in 2:
			var dir := (mid - site.centre).normalized().rotated(Vector3.UP, 0.6 * (i * 2 - 1))
			cam.global_position = mid + dir * (14.0 + 10.0 * i) + Vector3.UP * (7.0 + 8.0 * i)
			cam.aim_at(mid)
			await wait_seconds(3.0)
	else:
		check(view == null or view.fields == null, "Not drawn headless")

	# Part 2: the farmers come out and work (the dragon off out of their
	# sight: they run from an adult).
	var off := site.centre + (site.centre - w.castle_sites().by_id(site.castle_id).centre).normalized() * 200.0
	d = dragon()  # tp moves the dragon, not the free camera
	note("tp", DebugConsole.execute("tp %f %f" % [off.x, off.z]))
	await wait_seconds(1.0)
	note("dragon_from_farm", CastleSites.flat(dragon().global_position, site.centre))
	for i in work.plots.size():
		work.set_plot(i, FieldRules.STUBBLE if i % 2 == 0 else FieldRules.RIPE, &"wheat", ProduceRules.hours_of(w.clock))
	var farmers: Array[Creature] = []
	var t := 0.0
	# (They hid from the dragon in part 1: in a while they come out again.)
	while t < 60.0 and farmers.is_empty():
		await wait_seconds(1.0)
		t += 1.0
		farmers = _farmers(fw, site)
	note("farmers", farmers.size())
	check(farmers.size() == work.farmers_left, "Its farmers are out by day (%d of %d)" % [farmers.size(), work.farmers_left])
	var worker: Creature = null
	t = 0.0
	while t < 120.0 and worker == null:
		await wait_seconds(1.0)
		t += 1.0
		for c in _farmers(fw, site):
			# A plot job: TEND is pen work (milk, wool), its job_index a pen.
			if c.state == Creature.State.WORK and c.job != FarmerBrain.TEND:
				worker = c
	if worker == null:
		for c in _farmers(fw, site):
			note("farmer_%d" % c.id, "%s %s/%d at %s way %d/%d" % [c.state_name(), c.job, c.job_index, site.to_local(c.position), c.way_at, c.way.size()])
	check(worker != null, "A farmer works a plot (%.0f s)" % t)
	if worker != null:
		note("first_job", "%s plot %d after %.0f s" % [worker.job, worker.job_index, t])
		var plot_at := site.plots[worker.job_index].local if worker.job_index >= 0 and worker.job_index < site.plots.size() else Vector3.INF
		note("worker_at", "%s (plot %s, house %s)" % [site.to_local(worker.position), plot_at, fw.paths_of(site).places["house"]])
		check(worker.job_index < 0 or Vector2(site.plots[worker.job_index].centre.x - worker.position.x, site.plots[worker.job_index].centre.z - worker.position.z).length() < 3.0, "It works on the plot itself")
		if not is_headless():
			var cam := camera()
			var side := worker.forward().rotated(Vector3.UP, 1.2)
			cam.global_position = worker.position + side * 4.0 + Vector3.UP * 2.2
			cam.aim_at(worker.position + Vector3.UP * 0.8)
			await wait_seconds(1.5)


	# Part 3: the console.
	var listed := DebugConsole.execute("fields %s" % site.id)
	note("fields", listed)
	check(listed.contains("plot 0:"), "`fields` lists the plots")
	note("farmers_cmd", DebugConsole.execute("farmers %s" % site.id))
	note("barn_cmd", DebugConsole.execute("barn %s" % site.id))

	# A dragon eats a ripe wheat plot down to stubble.
	var session := main().session
	var k := _nearest_plot(site, off)
	var set_out := DebugConsole.execute("field %d ripe wheat %s" % [k, site.id])
	note("field_set", set_out)
	check(work.plots[k].stage == FieldRules.RIPE and work.plots[k].crop == &"wheat", "`field` sets a plot ripe wheat")
	var plot := site.plots[k]
	d = dragon()
	session.teleport_local(Vector3(plot.centre.x, w.shape.height_at(plot.centre.x, plot.centre.z) + 1.0, plot.centre.z))
	check(await wait_for_landing(20.0), "Lands on the wheat")
	DebugConsole.execute("setvital food 10")
	var food0 := d.vitals.food.value
	var player: NetPlayer = session.players.values()[0]
	d.input.eat = true
	await wait_seconds(0.5)
	note("last_feed", player.last_feed)
	check(player.last_feed == "crop:wheat", "It eats the wheat (%s)" % player.last_feed)
	t = 0.0
	while t < 30.0 and work.plots[k].stage == FieldRules.RIPE:
		await wait_seconds(0.5)
		t += 0.5
	d.input.eat = false
	note("food_gained", d.vitals.food.value - food0)
	var wheat := CropDef.by_id(&"wheat")
	check(work.plots[k].stage == FieldRules.STUBBLE, "Eaten down to stubble (%.0f s)" % t)
	check(d.vitals.food.value - food0 > FoodDef.load_by_id(&"wheat").food * wheat.portions * 0.8, "Food up by the plot's portions (%.1f)" % (d.vitals.food.value - food0))
	check(work.differs(), "The farm is saved now")

	# Away 2 km and a day on: the fields were worked out.
	var before := work.look_key()
	var far := site.centre + Vector3(2000.0, 0.0, 0.0)
	DebugConsole.execute("tp %f %f" % [far.x, far.z])
	await wait_seconds(3.0)
	check(not fw.is_live(site.id), "Its farmers fold away far off")
	DebugConsole.execute("time %f" % fposmod(w.clock.hour() - 0.01, 24.0))  # nearly a whole day on
	DebugConsole.execute("tp %f %f" % [site.centre.x + 200.0, site.centre.z])
	await wait_seconds(3.0)
	note("fields_next_day", work.describe())
	check(work.look_key() != before, "A day on, the fields moved on")
	var copy := FarmWork.of(site, site.plots.size())
	copy.from_save(JSON.parse_string(JSON.stringify(work.to_save())))
	check(copy.look_key() == work.look_key(), "Its save record holds the fields as they are")

	# At night the farmers go in.
	DebugConsole.execute("time 19.9")
	t = 0.0
	var had := false
	while t < 60.0:
		await wait_seconds(1.0)
		t += 1.0
		had = had or fw.is_live(site.id)
		if had and not fw.is_live(site.id):
			break
	check(had and not fw.is_live(site.id), "At nightfall the farmers go in (%.0f s)" % t)
	check(work.farmers_left == work.farmers_full, "None lost")


## The plot of `site` nearest `p`.
func _nearest_plot(site: FarmSite, p: Vector3) -> int:
	var best := 0
	for i in site.plots.size():
		if CastleSites.flat(site.plots[i].centre, p) < CastleSites.flat(site.plots[best].centre, p):
			best = i
	return best

func _farmers(fw: FarmWorkService, site: FarmSite) -> Array[Creature]:
	var out: Array[Creature] = []
	for cid: int in fw.live_of(site.id):
		var c := main().session.fauna.sim.get_creature(cid)
		if c != null:
			out.append(c)
	return out

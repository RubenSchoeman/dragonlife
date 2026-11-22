extends GutTest
## Phase 26 task 3: farmers. FarmPaths (ways through the yard and round
## the terrace), FarmerBrain (job choice, work, carry to the barn, flee,
## indoors at night) and FarmWorkService's farmers. See
## docs/design/farms.md, "Phase 26".


func _site(style: StringName, seed: int) -> FarmSite:
	var f := FarmSite.new()
	f.def = FarmDef.by_id(style)
	f.castle_id = &"t"
	f.id = &"t/0"
	f.centre = Vector3(0, 1.5, 0)
	f.base = 1.5
	f.ground_low = 0.0
	f.ground_high = 1.3
	f.footprint = FarmSites.YARD
	f.yaw = 0.3
	f.layout_seed = seed
	return f


func _check_yard_legs(p: FarmPaths, from: Vector3, way: PackedVector3Array, what: String) -> bool:
	var at := from
	for q in way:
		if p.in_yard(at) and p.in_yard(q) and not p.clear(at, q):
			fail_test("%s: a blocked leg %s -> %s" % [what, at, q])
			return false
		at = q
	return true


func test_paths_reach_every_door_gate_and_pen() -> void:
	var legs := 0
	for def: FarmDef in ContentRegistry.all("farms"):
		for seed in 24:
			var site := _site(def.id, seed * 7919 + 13)
			var p := FarmPaths.of(site)
			assert_true(p.place_node.has("barn") and p.place_node.has("house") and p.place_node.has("well"), "%s %d: places" % [def.id, seed])
			for name: String in p.places:
				if not p.in_yard(p.places[name]):
					continue
				assert_gte(int(p.place_node.get(name, -1)), 0, "%s %d: %s reached" % [def.id, seed, name])
				for other: String in ["gate_in", "barn", "house", "well"]:
					var w := p.way(p.places[other], p.places[name])
					assert_false(w.is_empty(), "%s %d: %s to %s" % [def.id, seed, other, name])
					if not _check_yard_legs(p, p.places[other], w, "%s %d %s->%s" % [def.id, seed, other, name]):
						return
					legs += w.size()
	gut.p("yard ways checked, %d legs" % legs)


func test_ways_out_to_the_fields_go_round_the_terrace() -> void:
	var site := _site(&"grain", 99)
	var p := FarmPaths.of(site)
	var h := site.footprint * 0.5
	for target: Vector3 in [Vector3(0, 0, h + 12.0), Vector3(h + 10.0, 0, 0), Vector3(-h - 9.0, 0, -h - 9.0), Vector3(3.0, 0, -h - 15.0)]:
		var w := p.way(p.places["barn"], target)
		assert_eq(w[w.size() - 1], target)
		var at: Vector3 = p.places["barn"]
		var left_yard := false
		for q in w:
			if not p.in_yard(at) and not p.in_yard(q):
				assert_true(p._off_yard(at, q), "outside legs keep off the terrace: %s -> %s" % [at, q])
			if not p.in_yard(q):
				left_yard = true
			at = q
		assert_true(left_yard)
		assert_true(w.has(p.places["foot"]), "out by the ramp's foot")
		# And back in.
		var back := p.way(target, p.places["house"])
		assert_eq(back[back.size() - 1], p.places["house"])
		assert_true(back.has(p.places["gate_out"]))


## Flat ground at y = 0 with the farm on it.
class FarmTerrain:
	extends CreatureTerrain
	var ground := FarmGround.new()

	func sample(x: float, z: float) -> Vector2:
		var f := ground.site_at(x, z)
		return Vector2(0.0 if f == null else ground.stand(f, x, z, 0.0), 0.0)


var _sim: FaunaSim
var _fw: FarmWorkService
var _fa: FarmAnimalService
var _f: FarmSite
var _hours := 8.0
var _none: Array[Dictionary] = []


func _world(style: StringName = &"farm") -> void:
	_f = _site(style, 77)
	var h := _f.footprint * 0.5
	# In front, by the gate ramp (the paths round the terrace are tested above).
	var spots := [Vector3(-9.0, 0, -h - 7.0), Vector3(9.0, 0, -h - 7.0), Vector3(-20.0, 0, -h - 6.0)]
	for i in spots.size():
		var p := FarmPlot.new()
		p.index = i
		p.local = spots[i]
		p.centre = _f.transform() * spots[i]
		p.centre.y = 0.0
		_f.plots.append(p)
	_f.plots_laid = true
	var t := FarmTerrain.new()
	t.ground.extra.append(_f)
	_sim = FaunaSim.new(t)
	_fa = FarmAnimalService.new(_sim)
	_fa.extra.append(_f)
	_fa.enabled = false
	_fw = FarmWorkService.new(null, _sim)
	_fw.extra.append(_f)
	_sim.farms = _fa.find
	_sim.farm_works = func(id: StringName) -> FarmWork: return _fw.work_of(_fw.find(id))
	_sim.farm_herds = func(id: StringName) -> FarmHerds: return _fa.herds_of(_fa.find(id))
	_sim.farm_paths = func(id: StringName) -> FarmPaths: return _fw.paths_of(_fw.find(id))
	_sim.hours = func() -> float: return _hours
	_hours = 8.0
	# Nothing to tend: the pens milked and the eggs taken.
	var herds := _fa.herds_of(_f)
	for kind: StringName in herds.full:
		herds.take(kind, 999, _hours)


## Runs the world `seconds` (sim steps of 0.1 s; the service once a
## second), the clock going `rate` in-game hours a second.
func _run(seconds: float, rate: float, dragons: Array[Dictionary] = []) -> void:
	var viewers: Array[Vector3] = [_f.centre]
	var steps := roundi(seconds / 0.1)
	for i in steps:
		if i % 10 == 0:
			_fw.update(viewers, _hours)
		_sim.step(0.1, viewers, dragons, _none)
		_hours += 0.1 * rate


func _farmers() -> Array[Creature]:
	var out: Array[Creature] = []
	for cid: int in _fw.live_of(_f.id):
		var c := _sim.get_creature(cid)
		if c != null:
			out.append(c)
	return out


func test_farmers_come_out_by_day_and_pick_urgent_jobs_first() -> void:
	_world()
	var w := _fw.work_of(_f)
	w.set_plot(0, FieldRules.STUBBLE, &"wheat", _hours)
	w.set_plot(1, FieldRules.RIPE, &"wheat", _hours)
	w.set_plot(2, FieldRules.PLOUGHED, &"", _hours)
	_run(1.0, 0.0)
	var farmers := _farmers()
	assert_eq(farmers.size(), 3, "a farm's farmers come out by day")
	for c in farmers:
		assert_true(_f.to_local(c.position).distance_to(_fw.paths_of(_f).places["house"]) < 1.5, "at the house door")
	_run(1.0, 0.0)
	var jobs := {}
	for c in _farmers():
		jobs[c.job] = int(jobs.get(c.job, 0)) + 1
	assert_eq(int(jobs.get(FieldRules.HARVEST, 0)), 1, "one harvests the ripe plot: %s" % str(jobs))
	assert_eq(int(jobs.get(FieldRules.PLOUGH, 0)), 1, "one ploughs: %s" % str(jobs))
	assert_eq(int(jobs.get(FieldRules.SOW, 0)), 1, "one sows: %s" % str(jobs))
	assert_eq(w.claims.size(), 3, "each job claimed once")
	assert_true(_fw.is_live(_f.id))


func test_a_farmer_works_plots_through_a_whole_cycle() -> void:
	_world()
	var turnip := CropDef.by_id(&"turnip")
	var hours := turnip.stage_hours
	turnip.stage_hours = PackedFloat32Array([1.0, 1.0, 1.0])  # one day is enough
	var w := _fw.work_of(_f)
	w._weights = {&"turnip": 1.0}
	w.set_plot(0, FieldRules.STUBBLE, &"turnip", _hours)
	for i in [1, 2]:
		w.set_plot(i, FieldRules.GROWING, &"turnip", _hours)
		w.plots[i].watered = true
	_hours = 6.5
	var seen := {}
	var worked := {}
	var t := 0.0
	while t < 900.0:
		for k in 10:
			_run(0.1, 0.03)
			seen[w.plots[0].stage] = true
			for c in _farmers():
				if c.state == Creature.State.WORK:
					worked[c.job] = true
		t += 1.0
		if OS.get_environment("FARMER_DEBUG") != "" and int(t) % 10 == 0:
			var parts := PackedStringArray()
			for c in _farmers():
				var l := _f.to_local(c.position)
				parts.append("%s/%d %s (%.0f,%.0f) way %d/%d" % [c.job, c.job_index, c.state_name(), l.x, l.z, c.way_at, c.way.size()])
			print("t %3.0f h %.2f p0 %s | %s" % [t, _hours, str(w.plots[0].to_save()), " | ".join(parts)])
		if int(w.store.units(&"turnip")) >= 15 and seen.has(FieldRules.RIPE):
			break
	turnip.stage_hours = hours
	gut.p("plot 0 went through %s in %.0f s (to %.1f h); jobs %s; barn %s; plot 0 %s" % [str(seen.keys()), t, _hours, str(worked.keys()), w.store.describe(), str(w.plots[0].to_save())])
	assert_false(FarmerBrain.is_night(_hours), "all by day")
	for stage in [FieldRules.STUBBLE, FieldRules.PLOUGHED, FieldRules.SOWN, FieldRules.SPROUTING, FieldRules.GROWING, FieldRules.RIPE]:
		assert_true(seen.has(stage), "plot 0 was %s" % FieldRules.STAGE_NAMES[stage])
	for job in [FieldRules.PLOUGH, FieldRules.SOW, FieldRules.WATER, FieldRules.HARVEST]:
		assert_true(worked.has(job), "a farmer worked at %s" % job)
	assert_gte(int(w.store.units(&"turnip")), 15, "three plots' harvests reached the barn")
	assert_true(w.differs(), "worked: saved")


func test_milking_fills_the_barn() -> void:
	_world(&"dairy")
	var w := _fw.work_of(_f)
	for i in w.plots.size():
		w.set_plot(i, FieldRules.GROWING, &"barley", _hours)
		w.plots[i].watered = true
	var herds := _fa.herds_of(_f)
	herds.produce.erase(&"cow")  # the cows full again
	var t := 0.0
	while t < 120.0 and int(w.store.units(&"milk")) == 0:
		_run(1.0, 0.0)
		t += 1.0
	assert_gt(int(w.store.units(&"milk")), 0, "milk carried to the barn (%.0f s)" % t)
	assert_lt(herds.stock(&"cow", _hours), 6.0, "the cows were milked")


func test_farmers_hide_from_a_dragon_and_poke_a_hatchling() -> void:
	_world()
	_run(2.0, 0.0)
	var farmers := _farmers()
	assert_eq(farmers.size(), 3)
	var c := farmers[0]
	var big: Array[Dictionary] = [{"id": 5, "position": c.position + Vector3(8, 0, 0), "length": 2.4}]
	_run(1.0, 0.0, big)
	assert_eq(c.job, FarmerBrain.HIDE, "in the yard: it runs for the house")
	assert_eq(c.state, Creature.State.FLEE)
	var t := 0.0
	while t < 30.0 and _fw.is_live(_f.id):
		_run(1.0, 0.0, big)
		t += 1.0
	assert_false(_fw.is_live(_f.id), "all in the house (%.0f s)" % t)
	assert_eq(_fw.work_of(_f).farmers_left, 3, "none lost")
	assert_gt(_fw.work_of(_f).hide_until, _hours)
	_run(3.0, 0.0)
	assert_eq(_farmers().size(), 0, "they stay in a while")
	_hours += FarmerBrain.HIDE_HOURS + 0.1
	_run(2.0, 0.0)
	assert_eq(_farmers().size(), 3, "and come out again")
	# Out on the fields it runs away instead.
	c = _farmers()[0]
	c.position = _f.transform() * Vector3(0.0, 0.0, -_f.footprint * 0.5 - 45.0)
	c.position.y = 0.0
	var at := c.position
	big = [{"id": 5, "position": at + Vector3(8, 0, 0), "length": 2.4}]
	_run(3.0, 0.0, big)
	assert_eq(c.state, Creature.State.FLEE)
	assert_ne(c.job, FarmerBrain.HIDE)
	assert_gt(c.position.distance_to(big[0]["position"]), 12.0, "away from the dragon")
	_run(25.0, 0.0)
	assert_ne(c.state, Creature.State.FLEE, "calm again once the dragon is gone")
	# A hatchling it goes for.
	var small: Array[Dictionary] = [{"id": 6, "position": c.position + Vector3(4, 0, 0), "length": 0.7}]
	_run(1.5, 0.0, small)
	assert_true(c.state in [Creature.State.ALERT, Creature.State.CHASE, Creature.State.ATTACK], "a hatchling it goes for (%s)" % c.state_name())


func test_with_the_house_broken_they_run_off_instead() -> void:
	_world()
	_f.set_broken(_f.layout().house.index)
	_run(2.0, 0.0)
	var c := _farmers()[0]
	var big: Array[Dictionary] = [{"id": 5, "position": c.position + Vector3(8, 0, 0), "length": 2.4}]
	_run(1.0, 0.0, big)
	assert_eq(c.state, Creature.State.FLEE)
	assert_ne(c.job, FarmerBrain.HIDE, "no house to hide in")


func test_farmers_go_in_at_night_and_out_in_the_morning() -> void:
	_world()
	_run(2.0, 0.0)
	assert_eq(_farmers().size(), 3)
	_hours = 19.95
	var t := 0.0
	while t < 90.0 and _fw.is_live(_f.id):
		_run(1.0, 0.01)
		t += 1.0
	assert_false(_fw.is_live(_f.id), "indoors by night (%.0f s)" % t)
	assert_eq(_fw.work_of(_f).farmers_left, 3, "all still there")
	_run(2.0, 0.0)
	assert_eq(_farmers().size(), 0, "none come out at night")
	_hours = 30.5  # 6:30 next morning
	_run(2.0, 0.0)
	assert_eq(_farmers().size(), 3, "out again in the morning")


func test_a_farmer_killed_is_struck_off_and_far_ones_fold() -> void:
	_world()
	_run(2.0, 0.0)
	var c := _farmers()[0]
	assert_true(_fw.died(c))
	_sim.remove(c.id)
	assert_eq(_fw.work_of(_f).farmers_left, 2)
	_fw.update([_f.centre + Vector3(1200, 0, 0)], _hours)
	assert_false(_fw.is_live(_f.id), "folded past LEAVE")
	assert_eq(_sim.creatures.size(), 0)
	_fw.update([_f.centre], _hours)
	assert_eq(_farmers().size(), 2, "the two left come back")


func test_the_time_away_is_worked_out_before_the_farmers_come_back() -> void:
	_world()
	_run(1.0, 0.0)
	var w := _fw.work_of(_f)
	for i in w.plots.size():
		w.set_plot(i, FieldRules.STUBBLE, &"wheat", _hours)
	_fw.update([_f.centre + Vector3(1200, 0, 0)], _hours)
	assert_false(_fw.is_live(_f.id))
	_hours += 24.0
	_run(1.0, 0.0)
	assert_true(_fw.is_live(_f.id), "back out")
	for p in w.plots:
		assert_gt(p.stage, FieldRules.STUBBLE, "a day away was worked out (%s)" % p.describe())

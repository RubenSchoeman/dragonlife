extends GutTest
## Phase 28 task 3: farms regrow the castle. A castle whose last soldier
## died is only empty while a farm of it has a farmer; its farms send
## recruits (CastleGarrison.levy: one a day per farm with FarmWork.KEEP
## farmers; mounted roles once a group is back), walking up the road near
## a player, counted at once away; the last farmer gone makes it a ruin.
## Farmers and pen heads regrow (one a day with KEEP left). Old saves:
## castles.json 3 -> 4. See docs/design/farms.md, "Phase 28".


## Flat ground at 0 with the castle's plinth and the farm's terrace on it.
class Ground:
	extends CreatureTerrain
	var castles := CastleGround.new()
	var farms := FarmGround.new()

	func sample(x: float, z: float) -> Vector2:
		var f := farms.site_at(x, z)
		if f != null:
			return Vector2(farms.stand(f, x, z, 0.0), 0.0)
		return Vector2(castles.height_at(x, z, 0.0), 0.0)


var _sim: FaunaSim
var _gs: GarrisonService
var _fw: FarmWorkService
var _castle: CastleSite
var _farm: FarmSite
var _edge: RoadEdge
var _none: Array[Dictionary] = []


func before_each() -> void:
	var ground := Ground.new()
	_sim = FaunaSim.new(ground)
	_castle = CastleSite.new()
	_castle.def = CastleDef.by_id(&"fort")
	_castle.id = &"a"
	_castle.footprint = _castle.def.footprint
	_castle.layout_seed = 5
	_castle.centre = Vector3(0.0, 3.0, 0.0)
	_castle.base = 3.0
	_castle.ground_high = 2.7
	_castle.ground_low = 0.0
	_castle.yaw = 0.3
	ground.castles.extra.append(_castle)
	var castle_foot := HumanBrain.gate_point(_castle, 1.5)
	var out := Vector3(castle_foot.x - _castle.centre.x, 0.0, castle_foot.z - _castle.centre.z).normalized()
	_farm = FarmSite.new()
	_farm.def = FarmDef.by_id(&"farm")
	_farm.castle_id = &"a"
	_farm.id = &"a/0"
	_farm.centre = Vector3(0.0, 1.5, 0.0) + out * 200.0
	_farm.base = 1.5
	_farm.ground_low = 0.0
	_farm.ground_high = 1.3
	_farm.footprint = FarmSites.YARD
	_farm.yaw = atan2(-out.x, out.z)
	_farm.layout_seed = 77
	_farm.plots_laid = true
	ground.farms.extra.append(_farm)
	_sim.castles = func(id: StringName) -> CastleSite: return _gs.find(id)
	_gs = GarrisonService.new(_sim)
	_gs.extra.append(_castle)
	_gs.enabled = false  # only the recruits are live
	_fw = FarmWorkService.new(null, _sim)
	_fw.extra.append(_farm)
	_fw.enabled = false
	_sim.farm_works = func(id: StringName) -> FarmWork: return _fw.work_of(_fw.find(id))
	_sim.farm_paths = func(id: StringName) -> FarmPaths: return _fw.paths_of(_fw.find(id))
	_edge = RoadEdge.new()
	_edge.kind = RoadEdge.FARM
	_edge.a = _castle.id
	_edge.b = _farm.id
	_edge.id = RoadEdge.id_of(_edge.a, _edge.b)
	_edge.a_foot = Vector3(castle_foot.x, 0.0, castle_foot.z)
	var foot := _farm.transform() * (_fw.paths_of(_farm).places["foot"] as Vector3)
	_edge.b_foot = Vector3(foot.x, 0.0, foot.z)
	_edge.a_point = _edge.a_foot
	_edge.b_point = _edge.b_foot
	for i in range(1, 8):
		_edge.points.append(_edge.a_foot.lerp(_edge.b_foot, float(i) / 8.0))
	_edge.routed = true
	_sim.farm_road = func(id: StringName) -> PackedVector3Array: return RoadFollow.line_from(_edge, id)
	_gs.farms = _fw.farmers_of
	_gs.farm_road = func(id: StringName) -> PackedVector3Array: return RoadFollow.line_from(_edge, id)


## Runs `seconds` (sim steps of 0.1 s; the garrison updates once a second)
## with a player at `viewer`.
func _run(seconds: float, viewer: Vector3) -> void:
	var viewers: Array[Vector3] = [viewer]
	for i in roundi(seconds / 0.1):
		if i % 10 == 0:
			_gs.update(viewers)
		for e in _sim.step(0.1, viewers, _none, _none):
			if e["type"] == "died":
				_gs.died(e["creature"])


## Every human of the fort struck off (none live).
func _kill_all(g: CastleGarrison) -> void:
	for role in g.roles():
		if role != CastleGarrison.HORSE and role != CastleGarrison.CATAPULT:
			var one: Array[StringName] = [role]
			while g.count(role) > 0:
				_gs.strike_off(_castle, one)


func test_empty_is_not_cleared() -> void:
	var g := CastleGarrison.of(_castle)
	for role in g.roles():
		if role != CastleGarrison.HORSE:
			while g.count(role) > 0:
				g.died(role)
	assert_true(g.is_empty(), "nobody left: empty")
	assert_false(g.is_cleared())
	assert_false(g.is_held())
	assert_eq(g.state_name(), "empty")
	assert_false(g.check_cleared(true), "a farm still has farmers: not a ruin")
	assert_true(g.is_empty())
	assert_true(g.check_cleared(false), "no farmer either: a ruin")
	assert_true(g.is_cleared())
	assert_false(g.is_empty(), "cleared is not empty")
	assert_eq(g.state_name(), "cleared")
	assert_eq(g.next_levy(), &"", "a ruin gets no recruits")


func test_levy_order_and_the_group_rule() -> void:
	var g := CastleGarrison.of(_castle)
	g.empty()
	g.cleared = false
	assert_true(g.is_empty())
	assert_eq(g.next_levy(), &"footman", "footmen first")
	var got: Array[StringName] = []
	var pending := {}
	for i in 13:
		var role := g.next_levy(pending)
		got.append(role)
		pending[role] = int(pending.get(role, 0)) + 1
	assert_eq(got.slice(0, 9), [&"footman", &"footman", &"footman", &"footman", &"footman", &"footman", &"archer", &"archer", &"archer"] as Array[StringName])
	assert_eq(got.slice(9, 12), [&"rider", &"rider", &"knight"] as Array[StringName], "then riders and the knight")
	assert_eq(got[12], &"", "full")


## Balance (task 4): an empty fort with two farms is full again in about
## 3.5 days (their recruits, then its own groups' regrowth); one farm: ~5.
func test_an_empty_fort_refills_in_days() -> void:
	for farms: int in [2, 1]:
		var g := CastleGarrison.of(_castle)
		var want := g.humans_left()
		g.empty()
		g.cleared = false
		var days := 0.0
		while g.humans_left() < want and days < 20.0:
			g.grow(0.01)
			for i in g.levy_due(0.01, farms):
				g.join(g.next_levy())
			days += 0.01
		assert_eq(g.humans_left(), want, "full again (%d farms)" % farms)
		if farms == 2:
			assert_between(days, 3.0, 4.0, "two farms: %.2f days" % days)
		else:
			assert_between(days, 4.5, 6.0, "one farm: %.2f days" % days)


func test_mounted_roles_wait_for_a_group() -> void:
	var g := CastleGarrison.of(_castle)
	# Only riders and the knight short, 3 humans left: they wait.
	for role in g.roles():
		if role != CastleGarrison.HORSE:
			g.left[role] = 0
	g.full[&"footman"] = 3
	g.full[&"archer"] = 0
	g.left[&"footman"] = 3
	g.left[CastleGarrison.HORSE] = 0
	assert_eq(g.humans_left(), 3)
	assert_eq(g.next_levy(), &"", "riders wait until a group of 4 is left")
	assert_eq(g.next_levy({&"archer": 1}), &"rider", "one on its way makes a group")
	g.full[&"footman"] = 4
	g.left[&"footman"] = 4
	assert_eq(g.next_levy(), &"rider", "a group of 4: riders come")
	assert_true(g.join(&"rider"))
	assert_eq(g.count(&"rider"), 1)
	assert_eq(g.count(CastleGarrison.HORSE), 1, "a rider brings a horse to a short stable")
	assert_true(g.join(&"rider"))
	assert_false(g.join(&"rider"), "riders full")


func test_levy_due_and_save() -> void:
	var g := CastleGarrison.of(_castle)
	g.died(&"footman")
	assert_eq(g.levy_due(0.25, 2), 0)
	assert_almost_eq(g.levy, 0.5, 0.0001)
	assert_eq(g.levy_due(0.5, 2), 1, "two farms: two a day")
	assert_almost_eq(g.levy, 0.5, 0.0001)
	assert_eq(g.levy_due(1.0, 0), 0, "no farm sends any")
	var rec := g.to_save()
	assert_almost_eq(float(rec["levy"]), 0.5, 0.0001)
	var h := CastleGarrison.of(_castle)
	h.from_save(JSON.parse_string(JSON.stringify(rec)))
	assert_almost_eq(h.levy, 0.5, 0.0001, "levy loaded")
	g.fill()
	assert_eq(g.levy_due(1.0, 2), 0, "full: none")
	assert_eq(g.levy, 0.0)
	# The service keeps it through castles.json.
	_gs.garrison_of(_castle).died(&"footman")
	_gs.garrison_of(_castle).levy = 0.25
	var other := GarrisonService.new(FaunaSim.new(null))
	other.extra.append(_castle)
	other.from_save(JSON.parse_string(JSON.stringify(_gs.to_save())))
	assert_almost_eq(other.garrison_of(_castle).levy, 0.25, 0.0001)


func test_farmers_regrow() -> void:
	var w := _fw.work_of(_farm)
	assert_eq(w.farmers_full, 3)
	w.farmer_died()
	assert_eq(w.farmers_left, 2)
	assert_eq(w.regrow_farmers(0.5), 0)
	assert_almost_eq(w.regrow, 0.5, 0.0001)
	var rec := w.to_save()
	assert_almost_eq(float(rec["farmer_regrow"]), 0.5, 0.0001, "saved")
	var w2 := FarmWork.of(_farm, w.plots.size())
	w2.from_save(JSON.parse_string(JSON.stringify(rec)))
	assert_almost_eq(w2.regrow, 0.5, 0.0001, "loaded")
	assert_eq(w.regrow_farmers(0.5), 1, "a day: one back")
	assert_eq(w.farmers_left, 3)
	assert_eq(w.regrow, 0.0, "full")
	w.farmer_died()
	w.farmer_died()
	assert_eq(w.regrow_farmers(5.0), 0, "one left: none come back")
	# Through the service (farms.json round trip).
	var out := {}
	_fw.add_to_save(out)
	var fw2 := FarmWorkService.new(null, null)
	fw2.extra.append(_farm)
	fw2.from_save(out)
	assert_eq(fw2.work_of(_farm).farmers_left, 1)
	w.farmers_left = 2
	assert_eq(_fw.regrow(1.0), {_farm.id: 1})


func test_pen_heads_regrow() -> void:
	var h := FarmHerds.of(_farm)
	var kinds := h.full.keys()
	assert_false(kinds.is_empty())
	var big: StringName = &""
	for k: StringName in kinds:
		if int(h.full[k]) >= 3:
			big = k
	assert_ne(big, &"", "a pen of 3 or more")
	h.died(big)
	assert_eq(h.regrow_heads(0.5), {})
	var rec := h.to_save()
	assert_true(rec.has("pen_regrow"))
	var h2 := FarmHerds.of(_farm)
	h2.from_save(JSON.parse_string(JSON.stringify(rec)))
	assert_almost_eq(float(h2.regrow[big]), 0.5, 0.0001)
	assert_eq(h.regrow_heads(0.5), {big: 1}, "a day: one back")
	assert_eq(h.count(big), int(h.full[big]))
	h.left[big] = 1
	assert_eq(h.regrow_heads(3.0), {}, "one left: none come back")
	var fa := FarmAnimalService.new(_sim)
	fa.extra.append(_farm)
	fa.herds_of(_farm).died(big)
	assert_eq(fa.regrow(1.0), {_farm.id: {big: 1}})


func test_empty_castle_and_the_last_farmer() -> void:
	var g := _gs.garrison_of(_castle)
	_kill_all(g)
	assert_true(g.is_empty(), "farmers left: empty")
	assert_false(g.cleared)
	assert_eq(_gs.take_emptied(), [&"a"] as Array[StringName], "told once")
	assert_eq(_gs.take_cleared(), [] as Array[StringName])
	assert_eq(RaidRules.spare(g, _castle.def), 0, "an empty castle raids nobody")
	assert_eq(SallyRules.size(g, _castle.def), 0, "nor sallies")
	assert_gt(g.count(CastleGarrison.HORSE), 0, "its stable keeps its horses")
	# The farmers die one by one; the last makes it a ruin.
	var w := _fw.work_of(_farm)
	w.farmer_died()
	w.farmer_died()
	_gs.check_ruins()
	assert_false(g.cleared, "one farmer holds it")
	w.farmer_died()
	_gs.check_ruins()
	assert_true(g.cleared, "the last farmer gone: a ruin")
	assert_eq(_gs.take_cleared(), [&"a"] as Array[StringName])
	assert_eq(g.count(CastleGarrison.HORSE), 0, "its horses ran off")
	assert_true(_gs.take_emptied().is_empty())


func test_without_farms_the_last_soldier_clears_it() -> void:
	_gs.farms = Callable()
	var g := _gs.garrison_of(_castle)
	_kill_all(g)
	assert_true(g.cleared, "no farms: cleared as before")


func test_recruits_are_counted_at_once_away() -> void:
	var g := _gs.garrison_of(_castle)
	_kill_all(g)
	_gs.take_emptied()
	var far: Array[Vector3] = [_castle.centre + Vector3(3000, 0, 0)]
	_gs.update(far)
	assert_eq(_fw.work_of(_farm).farmers_left, 3)
	var out := _gs.regrow(1.0)
	assert_eq(out.get(&"a", []), [&"footman"] as Array[StringName], "one farm: one a day, counted")
	assert_true(_gs.recruits.is_empty(), "nobody walks")
	assert_eq(g.humans_left(), 1)
	assert_false(g.is_empty(), "held again")
	# 2.5 days: one a day from the farm, and the one holding it regrows a
	# group's one a day on top.
	_gs.regrow(2.5)
	assert_eq(g.humans_left(), 5)
	# A farm with one farmer sends none.
	_fw.work_of(_farm).farmers_left = 1
	assert_true(_gs.levy_farms(&"a").is_empty(), "one farmer: no recruits")
	var before := g.humans_left()
	g.regrow = 0.0
	g.levy = 0.0
	_gs.regrow(0.4)  # two groups: 0.8 of one
	assert_eq(g.humans_left(), before, "group regrowth only, under one")


func test_a_recruit_walks_up_the_road_near_a_player() -> void:
	var g := _gs.garrison_of(_castle)
	_kill_all(g)
	var viewer := _farm.centre
	_run(1.0, viewer)
	_gs.regrow(1.0)
	assert_eq(_gs.recruits.size(), 1, "a recruit walks")
	assert_eq(g.humans_left(), 0, "not counted yet")
	var cid: int = _gs.recruits.keys()[0]
	var c := _sim.get_creature(cid)
	assert_not_null(c)
	assert_eq(c.def.id, &"footman")
	assert_lt(CastleSites.flat(c.position, _edge.b_foot), 3.0, "from the foot of the farm's ramp")
	assert_true(RoadFollow.is_on_trip(c), "on the road")
	var t := 0.0
	while t < 400.0 and _gs.recruits.has(cid):
		_run(1.0, viewer)
		t += 1.0
	assert_false(_gs.recruits.has(cid), "it got there (%.0f s)" % t)
	assert_gt(t, 200.0 / c.def.walk_speed / 2.5, "at a walk")
	assert_true(_sim.creatures.has(cid), "and lives in the castle")
	assert_eq(g.humans_left(), 1, "counted")
	assert_eq(_gs.live_of(&"a").get(cid), &"footman", "a live one of the garrison")
	assert_eq(c.raid, 0)
	assert_true(_castle.covers(c.home.x, c.home.z), "a courtyard spot as home")
	assert_true(g.is_held())


func test_a_recruit_killed_brings_nobody_and_one_folded_is_counted() -> void:
	var g := _gs.garrison_of(_castle)
	_kill_all(g)
	var viewer := _farm.centre
	_run(1.0, viewer)
	_gs.regrow(1.0)
	var cid: int = _gs.recruits.keys()[0]
	assert_true(_gs.died(_sim.get_creature(cid)), "a recruit's death is the garrison's")
	assert_true(_gs.recruits.is_empty())
	assert_eq(g.humans_left(), 0, "killed on the way: nothing gained")
	assert_true(g.is_empty())
	_gs.regrow(1.0)
	assert_eq(_gs.recruits.size(), 1, "the next one")
	cid = _gs.recruits.keys()[0]
	_run(1.0, _castle.centre + Vector3(5000, 0, 0))
	assert_true(_gs.recruits.is_empty(), "nobody near: folded")
	assert_false(_sim.creatures.has(cid))
	assert_eq(g.humans_left(), 1, "and counted")


func test_old_cleared_castles_empty_their_farms() -> void:
	var r := SaveMigrations.upgrade("castles", {"format": 3, "castles": {
		"a": {"garrison": {"footman": 0, "archer": 0, "horse": 0}, "cleared": true},
		"b": {"garrison": {"footman": 0, "archer": 0, "catapult": 1}},
		"c": {"garrison": {"footman": 2, "archer": 0}},
	}})
	assert_false(r.has("error"))
	var d: Dictionary = r["data"]
	assert_eq(int(d["format"]), 4)
	assert_eq(SaveMigrations.current("castles"), 4)
	assert_true(d["castles"]["a"]["farms_emptied"])
	assert_true(d["castles"]["b"]["farms_emptied"], "no human left under the old rule: cleared")
	assert_true(d["castles"]["b"]["cleared"])
	assert_false(d["castles"]["c"].has("farms_emptied"), "held: untouched")
	# The server strikes the farmers off once.
	var gs := GarrisonService.new(_sim)
	gs.extra.append(_castle)
	gs.from_save({"a": d["castles"]["a"]})
	assert_eq(gs.farms_to_empty, [&"a"] as Array[StringName])
	assert_eq(_fw.empty_farms_of(_castle), 1)
	assert_eq(_fw.work_of(_farm).farmers_left, 0)
	assert_false(JSON.stringify(gs.to_save()).contains("farms_emptied"), "the flag is dropped")
	var out := {}
	_fw.add_to_save(out)
	assert_eq(int(out[String(_farm.id)]["farmers"]), 0, "saved in farms.json")

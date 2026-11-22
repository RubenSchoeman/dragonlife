extends GutTest
## Phase 28 task 1: the farm alarm and the castle's sally. SallyRules; a
## farmer out on the fields runs to the castle along the road; a farm's
## alarm sends a sally down the road (SallyService), it stands at the farm,
## turns home once the dragon is gone and marches back into the courtyard;
## with nobody near it is home at once. See docs/design/farms.md, "Phase 28".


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
var _fa: FarmAnimalService
var _sallies: SallyService
var _castle: CastleSite
var _farm: FarmSite
var _edge: RoadEdge
var _hours := 10.0
var _now := 0.0
var _none: Array[Dictionary] = []
var _alarms := 0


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
	# The farm 200 m out of the castle's gate, its front facing the castle.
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
	_fa = FarmAnimalService.new(_sim)
	_fa.extra.append(_farm)
	_fa.enabled = false
	_fw = FarmWorkService.new(null, _sim)
	_fw.extra.append(_farm)
	_sim.farms = _fa.find
	_sim.farm_works = func(id: StringName) -> FarmWork: return _fw.work_of(_fw.find(id))
	_sim.farm_herds = func(id: StringName) -> FarmHerds: return _fa.herds_of(_fa.find(id))
	_sim.farm_paths = func(id: StringName) -> FarmPaths: return _fw.paths_of(_fw.find(id))
	_sim.hours = func() -> float: return _hours
	# A straight road from the castle's gate to the farm's ramp foot.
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
	_sallies = SallyService.new(_gs, _fw)
	_sallies.road_of = func(_f: FarmSite) -> RoadEdge: return _edge
	_hours = 10.0
	_now = 0.0
	_alarms = 0
	# Nothing to tend: the pens milked and the eggs taken.
	var herds := _fa.herds_of(_farm)
	for kind: StringName in herds.full:
		herds.take(kind, 999, _hours)


## Runs `seconds` (sim steps of 0.1 s; services once a second) with
## `dragons` about and a player at `viewer` (default: the farm).
func _run(seconds: float, dragons: Array[Dictionary] = [], viewer: Vector3 = Vector3.INF) -> void:
	var viewers: Array[Vector3] = [_farm.centre if viewer == Vector3.INF else viewer]
	var at: Array[Vector3] = []
	for d in dragons:
		at.append(d["position"])
	for i in roundi(seconds / 0.1):
		if i % 10 == 0:
			_fw.update(viewers, _hours)
			_sallies.update(_now, at, viewers)
		for e in _sim.step(0.1, viewers, dragons, _none):
			if e["type"] == "farm_alarm":
				_alarms += 1
				_sallies.alarm(e["farm"], _now)
		_now += 0.1


func _members(p: Dictionary) -> Array[Creature]:
	var out: Array[Creature] = []
	for cid: int in p["members"]:
		var c := _sim.get_creature(cid)
		if c != null:
			out.append(c)
	return out


func test_rules() -> void:
	var g := CastleGarrison.of(_castle)
	assert_eq(SallyRules.size(g, _castle.def), mini(_castle.def.sally_max, RaidRules.spare(g, _castle.def)))
	assert_eq(SallyRules.size(g, _castle.def), 4, "a fort sends 4")
	g.empty()
	assert_eq(SallyRules.size(g, _castle.def), 0, "nobody left: none")
	assert_true(SallyRules.is_sally(-3))
	assert_false(SallyRules.is_sally(3))
	assert_eq(SallyRules.turn_home(4, 1, 5.0, 30.0), "")
	assert_ne(SallyRules.turn_home(4, 2, 5.0, 30.0), "", "half dead")
	assert_ne(SallyRules.turn_home(4, 0, SallyRules.CALM, 30.0), "", "calm")
	assert_ne(SallyRules.turn_home(4, 0, 0.0, SallyRules.MAX_SECONDS), "", "time is up")
	assert_true(SallyRules.near_farm(_farm.centre + Vector3(100, 0, 0), _farm.centre))
	assert_false(SallyRules.near_farm(_farm.centre + Vector3(200, 0, 0), _farm.centre))
	assert_lt(_farm.to_local(_castle.centre).z, 0.0, "the farm faces its castle")


func test_a_farmer_on_the_fields_runs_to_the_castle_by_road() -> void:
	_run(2.0)
	var farmers := _fw.live_of(_farm.id).keys()
	assert_eq(farmers.size(), 3)
	var c := _sim.get_creature(farmers[0])
	c.position = _farm.transform() * Vector3(30.0, 0.0, 30.0)
	c.position.y = 0.0
	var big: Array[Dictionary] = [{"id": 5, "position": c.position + Vector3(8, 0, 0), "length": 2.4}]
	_run(1.0, big)
	assert_eq(c.job, FarmerBrain.ROAD, "out on the fields: to the castle by road")
	assert_eq(c.state, Creature.State.FLEE)
	assert_gt(_alarms, 0, "it raised the farm's alarm")
	var t := 0.0
	var nearest := INF
	while t < 90.0 and _sim.creatures.has(c.id):
		_run(1.0)
		t += 1.0
		if _sim.creatures.has(c.id):
			nearest = minf(nearest, CastleSites.flat(c.position, _edge.a_foot))
	assert_false(_sim.creatures.has(c.id), "it reached the castle and went in (%.0f s)" % t)
	assert_lt(nearest, RoadFollow.ARRIVED + 4.0, "by the castle's gate")
	assert_eq(_fw.work_of(_farm).farmers_left, 3, "none lost")
	assert_gt(_fw.work_of(_farm).hide_until, _hours, "the farm keeps its farmers in a while")


func test_the_alarm_sends_a_sally_down_the_road_and_home_again() -> void:
	_run(2.0)
	var c := _sim.get_creature(_fw.live_of(_farm.id).keys()[0])
	var dragon: Array[Dictionary] = [{"id": 5, "position": c.position + Vector3(10, 0, 0), "length": 2.4}]
	_run(1.0, dragon)
	assert_eq(_sallies.sent, 1, "the alarm brought a sally")
	var p := _sallies.sally_of(_farm.id)
	assert_false(p.is_empty())
	assert_lt(int(p["id"]), 0, "a sally's id is negative")
	assert_eq(int(p["size"]), 4)
	var before := _gs.garrison_of(_castle).humans_left()
	for m in _members(p):
		assert_true(RoadFollow.is_on_trip(m), "on the road")
		assert_eq(m.raid, int(p["id"]))
	# A second alarm sends nobody more.
	assert_eq(_sallies.alarm(_farm.id, _now), 0, "one sally per farm")
	# The dragon flies off high; they march down the road to the farm.
	var t := 0.0
	var far_off: Array[Dictionary] = []
	var at := 0
	while t < 120.0:
		_run(1.0, far_off)
		t += 1.0
		at = 0
		for m in _members(p):
			if CastleSites.flat(m.position, p["to"]) <= SallyRules.AT_FARM + 1.0:
				at += 1
		if at == int(p["size"]) or p["home"]:
			break
	assert_eq(at, 4, "all at the farm (%.0f s)" % t)
	# Nothing near the farm: home once calm.
	t = 0.0
	while t < 200.0 and not _sallies.sallies.is_empty():
		_run(1.0)
		t += 1.0
	assert_true(_sallies.sallies.is_empty(), "the sally is over (%.0f s)" % t)
	assert_eq(p["why"], "the dragon is gone")
	assert_eq(int(p["back"]), 4, "all back in the courtyard")
	assert_eq(_gs.garrison_of(_castle).humans_left(), before, "nobody lost")
	var home := 0
	for cid: int in _gs.live_of(_castle.id):
		var m := _sim.get_creature(cid)
		if m != null and m.def is HumanDef:
			assert_eq(m.raid, 0)
			assert_true(_castle.covers(m.position.x, m.position.z))
			home += 1
	assert_eq(home, 4, "they live in the castle again")


func test_a_sally_fights_a_dragon_at_the_farm() -> void:
	var id := _sallies.alarm(_farm.id, _now)
	assert_ne(id, 0)
	var p := _sallies.sally_of(_farm.id)
	var dragon: Array[Dictionary] = [{"id": 5, "position": _edge.b_foot + Vector3(0, 0, 0), "length": 2.4}]
	var fought := false
	var t := 0.0
	while t < 90.0 and not fought:
		_run(1.0, dragon)
		t += 1.0
		for m in _members(p):
			if m.state in [Creature.State.CHASE, Creature.State.ATTACK, Creature.State.SHOOT] and m.target == -5:
				fought = true
	assert_true(fought, "they go for the dragon at the farm (%.0f s)" % t)
	assert_false(p["home"], "it stays while the dragon is there")


func test_nobody_near_brings_the_sally_home_at_once() -> void:
	var id := _sallies.alarm(_farm.id, _now)
	assert_ne(id, 0)
	var left := _gs.garrison_of(_castle).humans_left()
	_run(1.0, [], Vector3(5000, 0, 5000))
	assert_true(_sallies.sallies.is_empty(), "folded")
	assert_eq(_sallies.ended, 1)
	assert_eq(_gs.garrison_of(_castle).humans_left(), left, "all counted home")
	for c: Creature in _sim.creatures.values():
		assert_ne(c.raid, id)


func test_an_empty_castle_sends_nobody() -> void:
	_gs.empty(_castle)
	assert_eq(_sallies.alarm(_farm.id, _now), 0)
	assert_eq(_sallies.sent, 0)

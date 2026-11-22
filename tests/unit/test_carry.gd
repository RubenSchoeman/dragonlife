extends GutTest
## Phase 28 task 2: farmers carry goods to the castle's store by road.
## CarryRules (load hours, a load by weight); off-screen loads shipped once
## (the saved hour); a live farmer takes a load from the barn down the road
## to the castle and walks back; killed on the road the load is lost, folded
## on the way it is delivered. See docs/design/farms.md, "Phase 28".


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
var _castle: CastleSite
var _farm: FarmSite
var _edge: RoadEdge
var _hours := 10.0
var _now := 0.0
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
	_fw.castle_store = _gs.store_add
	_hours = 10.0
	_now = 0.0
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
		for e in _sim.step(0.1, viewers, dragons, _none):
			if e["type"] == "died":
				_fw.died(e["creature"])
		_now += 0.1
		_hours += 0.1 / 3600.0


func _carter() -> Creature:
	for cid: int in _fw.live_of(_farm.id):
		var c := _sim.get_creature(cid)
		if c != null and c.job == FarmerBrain.CART:
			return c
	return null


## A farm's work with no plots (only the store moves) shipping into `out`.
func _bare(out: Array) -> FarmWork:
	var w := FarmWork.of(_farm, 0)
	w.ship = func(load: Array) -> void: out.append(load)
	return w


func test_load_hours() -> void:
	assert_eq(CarryRules.hours_between(9.0, 40.0), [10.0, 15.0, 34.0, 39.0] as Array[float])
	assert_eq(CarryRules.hours_between(10.0, 15.0), [15.0] as Array[float], "after, up to and with")
	assert_true(CarryRules.hours_between(15.0, 33.0).is_empty())
	assert_eq(CarryRules.hours_between(-INF, 1000.0).size(), 20, "no further back than MAX_BACK")
	assert_eq(CarryRules.due(9.0, 10.5), 10.0)
	assert_eq(CarryRules.due(10.0, 10.5), -INF, "carried already")
	assert_eq(CarryRules.due(0.0, 14.0), -INF, "10:00 is past the slack")
	assert_eq(CarryRules.due(0.0, 15.2), 15.0)


func test_a_load_by_weight() -> void:
	var st := FarmStore.new(200)
	st.add(&"wool", 20.0)
	st.add(&"milk", 5.0)
	assert_eq(CarryRules.load(st), [[&"wool", 12]], "the most units first: 12 wool is 60 kg")
	assert_eq(st.units(&"wool"), 8.0)
	st = FarmStore.new(200)
	st.add(&"eggs", 9.0)
	st.add(&"milk", 3.0)
	st.add(&"wheat", 2.0)
	var got := CarryRules.load(st)
	assert_eq(got, [[&"eggs", 9], [&"milk", 2]], "eggs 36 kg, then 2 milk fill the 60")
	assert_almost_eq(CarryRules.kg_of(got), 60.0, 0.01)
	assert_eq(CarryRules.units_of(got), 11)
	assert_eq(st.units(&"wheat"), 2.0)
	st = FarmStore.new(200)
	st.add(&"eggs", 9.0)
	assert_true(CarryRules.load(st).is_empty(), "under MIN_UNITS: no load")
	assert_eq(st.units(&"eggs"), 9.0)
	st.add(&"beef", 5.0)
	assert_eq(CarryRules.load(st), [[&"eggs", 9]], "eggs first (most units); a 25 kg beef does not fit in the 24 kg left")


func test_off_screen_loads_shipped_once() -> void:
	var out: Array = []
	var w := _bare(out)
	w.store_add(&"eggs", 40.0, false)
	w.advance(9.0)
	assert_eq(w.carried, 9.0, "the first look: no loads from before it")
	assert_true(out.is_empty())
	w.advance(40.0)
	assert_eq(out.size(), 3, "10:00, 15:00 and 10:00 the next day; at 15:00 nothing was left")
	assert_eq(out[0], [[&"eggs", 15]])
	assert_eq(w.store.units(&"eggs"), 0.0 + 40.0 - 15.0 * 2.0 - 10.0)
	assert_eq(w.carried, 39.0)
	assert_true(w.touched, "a load makes the farm saved")
	var rec := w.to_save()
	assert_eq(float(rec["carried"]), 39.0)
	w.advance(41.0)
	assert_eq(out.size(), 3, "no load twice")
	# After a restart: the saved hour holds.
	var out2: Array = []
	var w2 := _bare(out2)
	w2.from_save(rec)
	w2.store_add(&"eggs", 30.0, false)
	w2.advance(41.0)
	assert_true(out2.is_empty(), "nothing shipped again")
	w2.advance(58.5)
	assert_eq(out2.size(), 1, "the next day's 10:00 only (58.5 is 10:30)")


func test_no_loads_while_live_nor_without_a_castle() -> void:
	var out: Array = []
	var w := _bare(out)
	w.store_add(&"eggs", 40.0, false)
	w.advance(9.0)
	w.advance(16.0, true)
	assert_true(out.is_empty(), "its farmers carry loads themselves")
	w.advance(17.0)
	assert_true(out.is_empty(), "nor are the live hours' loads worked out after")
	var none := FarmWork.of(_farm, 0)
	none.store_add(&"eggs", 40.0, false)
	none.advance(9.0)
	none.advance(40.0)
	assert_eq(none.store.units(&"eggs"), 40.0, "no castle store: nothing leaves")
	assert_false(none.touched)


func test_castle_store_saved() -> void:
	assert_eq(_gs.store_of(_castle.id).capacity, 300, "a fort holds 300")
	# Phase 29: it starts with its start stock (not saved until changed).
	_gs.store_of(_castle.id).goods.clear()
	_gs.store_add(_castle.id, [[&"eggs", 15], [&"milk", 2]])
	var rec := _gs.to_save()
	assert_eq(rec[String(_castle.id)]["store"], {"eggs": 15.0, "milk": 2.0})
	assert_false(rec[String(_castle.id)].has("garrison"), "a whole garrison is not saved")
	var gs2 := GarrisonService.new(_sim)
	gs2.extra.append(_castle)
	gs2.from_save(rec)
	assert_eq(gs2.store_of(_castle.id).units(&"eggs"), 15.0)
	assert_eq(CastleDef.by_id(&"castle").store_capacity, 500)


func test_a_farmer_carries_a_load_down_the_road_and_back() -> void:
	_hours = 9.95
	_run(1.0)
	var w := _fw.work_of(_farm)
	assert_eq(w.carried, 9.95)
	w.store_add(&"eggs", 30.0)
	_hours = 10.05
	var c: Creature = null
	var t := 0.0
	while t < 60.0 and c == null:
		_run(1.0)
		t += 1.0
		c = _carter()
	assert_not_null(c, "a farmer takes the cart at 10:00")
	t = 0.0
	while t < 60.0 and c.job_index == FarmerBrain.CART_BARN:
		_run(1.0)
		t += 1.0
	assert_eq(c.job_index, FarmerBrain.CART_OUT, "the load taken at the barn (%.0f s)" % t)
	assert_eq(c.carry, [[&"eggs", 15]])
	assert_true(w.store.units(&"eggs") <= 15.0)
	assert_eq(_carter(), c, "one cart a farm")
	var store := _gs.store_of(_castle.id)
	var nearest := INF
	t = 0.0
	while t < 400.0 and c.job_index == FarmerBrain.CART_OUT:
		_run(1.0)
		t += 1.0
		nearest = minf(nearest, CastleSites.flat(c.position, _edge.a_foot))
	assert_eq(c.job_index, FarmerBrain.CART_BACK, "at the castle (%.0f s)" % t)
	assert_lt(nearest, RoadFollow.ARRIVED + 4.0, "by the castle's gate")
	assert_eq(store.units(&"eggs"), 15.0, "the load is in the castle's store")
	assert_true(c.carry.is_empty())
	t = 0.0
	while t < 400.0 and c.job == FarmerBrain.CART:
		_run(1.0)
		t += 1.0
	assert_ne(c.job, FarmerBrain.CART, "back at the farm (%.0f s)" % t)
	assert_lt(CastleSites.flat(c.position, _edge.b_foot), RoadFollow.ARRIVED + 4.0, "at the farm's ramp")
	assert_true(_sim.creatures.has(c.id))
	_run(10.0)
	assert_ne(c.job, FarmerBrain.CART, "no second load the same hour")


func test_killed_on_the_road_the_load_is_lost_folded_it_is_delivered() -> void:
	_hours = 9.95
	_run(1.0)
	var w := _fw.work_of(_farm)
	w.store_add(&"eggs", 40.0)
	_hours = 10.05
	var c: Creature = null
	var t := 0.0
	while t < 120.0 and (c == null or c.job_index != FarmerBrain.CART_OUT or c.way_at < c.way.size()):
		_run(1.0)
		t += 1.0
		c = _carter() if c == null else c
	assert_not_null(c)
	assert_eq(c.job_index, FarmerBrain.CART_OUT, "out on the road (%.0f s)" % t)
	# Folded (the player went off): the load gets there.
	_fw.fold(_farm.id)
	var store := _gs.store_of(_castle.id)
	assert_eq(store.units(&"eggs"), 15.0, "folded on the way: delivered")
	# The next load: killed on the road, it is lost.
	w.cart_wanted = true
	_run(2.0)
	c = null
	t = 0.0
	while t < 120.0 and (c == null or c.job_index != FarmerBrain.CART_OUT or c.way_at < c.way.size()):
		_run(1.0)
		t += 1.0
		c = _carter() if c == null else c
	assert_not_null(c)
	assert_eq(c.job_index, FarmerBrain.CART_OUT)
	var left := w.store.units(&"eggs")
	_sim.damage(c.id, 1.0e6)
	for e in _sim.step(0.1, [_farm.centre] as Array[Vector3], [] as Array[Dictionary], _none):
		if e["type"] == "died":
			_fw.died(e["creature"])
	assert_false(_sim.creatures.has(c.id), "killed")
	assert_eq(store.units(&"eggs"), 15.0, "nothing more reached the castle")
	assert_eq(w.store.units(&"eggs"), left, "nor went back to the barn")
	assert_eq(w.farmers_left, 2)


func test_a_dragon_before_it_leaves_puts_the_load_back() -> void:
	_hours = 9.95
	_run(1.0)
	var w := _fw.work_of(_farm)
	w.store_add(&"eggs", 30.0)
	_hours = 10.05
	var c: Creature = null
	var t := 0.0
	while t < 60.0 and (c == null or c.job_index != FarmerBrain.CART_OUT):
		_run(0.5)
		t += 0.5
		c = _carter() if c == null else c
	assert_not_null(c)
	assert_eq(c.job_index, FarmerBrain.CART_OUT, "the load taken")
	assert_true(c.way_at < c.way.size(), "still in the farm")
	var big: Array[Dictionary] = [{"id": 5, "position": c.position + Vector3(8, 0, 0), "length": 2.4}]
	_run(0.5, big)
	assert_ne(c.job, FarmerBrain.CART, "it gave up the cart")
	assert_true(c.carry.is_empty())
	assert_eq(w.store.units(&"eggs"), 30.0, "the load is back in the store")

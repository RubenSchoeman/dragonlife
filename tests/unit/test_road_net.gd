extends GutTest
## RoadNet: which roads there are. Castles within 4 km with no third castle
## nearer to both are joined (the same from either end); each farm has a
## road to its castle; roads end just past the gate ramps, on the ground.
## See docs/design/farms.md.

const SPAN := 3

var _shape: TerrainShape
var _castles: CastleSites
var _net: RoadNet
var _list: Array[CastleSite] = []


func before_all() -> void:
	_shape = TerrainShape.new(1)
	_castles = CastleSites.new(_shape, BiomeSet.load_content())
	_net = RoadNet.new(FarmSites.new(_castles))
	for x in range(-SPAN, SPAN + 1):
		for z in range(-SPAN, SPAN + 1):
			var c := _castles.site_of(Vector2i(x, z))
			if c != null:
				_list.append(c)
	var started := Time.get_ticks_usec()
	var roads := {}
	var degree := 0
	for c in _list:
		for r in _net.roads_of(c):
			roads[r.id] = r
			if r.kind == RoadEdge.CASTLE:
				degree += 1
	var castle_roads := roads.values().filter(func(r: RoadEdge) -> bool: return r.kind == RoadEdge.CASTLE)
	gut.p("%d castles, %d roads (%d castle to castle, %.1f a castle), %.2f ms a castle" % [_list.size(), roads.size(),
			castle_roads.size(), degree / maxf(_list.size(), 1.0), (Time.get_ticks_usec() - started) / 1000.0 / maxf(_list.size(), 1.0)])


func test_ids_are_the_same_from_either_end() -> void:
	assert_eq(RoadEdge.id_of(&"1_2", &"0_5"), RoadEdge.id_of(&"0_5", &"1_2"))
	assert_eq(RoadEdge.id_of(&"0_5", &"1_2"), &"0_5|1_2")
	for c in _list:
		for r in _net.roads_of(c):
			assert_true(r.has_end(c.id), "%s ends at %s" % [r.id, c.id])
			assert_lt(String(r.a), String(r.b))
			assert_eq(_net.by_id(r.id), r, "found again by id %s" % r.id)
	for bad: StringName in [&"", &"nonsense", &"0_0", &"0_0|999_999", &"0_0|0_0/9"]:
		assert_null(_net.by_id(bad), "no road %s" % bad)


func test_castle_roads_are_symmetric_and_shared() -> void:
	for c in _list:
		for r in _net.roads_of(c):
			if r.kind != RoadEdge.CASTLE:
				continue
			var other := _castles.by_id(r.b if r.a == c.id else r.a)
			assert_true(_net.roads_of(other).has(r), "%s: the same road from %s" % [r.id, other.id])
			assert_true(_net.joined(other, c) and _net.joined(c, other))


func test_neighbours_are_the_relative_neighbourhood_graph() -> void:
	var joined := 0
	var isolated := 0
	for c in _list:
		var near := _castles.near(c.centre, RoadNet.MAX_CASTLE_ROAD)
		var ns := _net.neighbours(c)
		for other in near:
			if other == c:
				continue
			var d := CastleSites.flat(c.centre, other.centre)
			var between := false
			for x in _castles.near(c.centre, d):
				if x != c and x != other and CastleSites.flat(x.centre, c.centre) < d and CastleSites.flat(x.centre, other.centre) < d:
					between = true
			assert_eq(ns.has(other), not between, "%s - %s (%.0f m): joined unless a castle stands between" % [c.id, other.id, d])
			if ns.has(other):
				joined += 1
		# Its nearest neighbour is always joined.
		if near.size() > 1:
			assert_true(ns.has(near[1]), "%s: joined to its nearest, %s" % [c.id, near[1].id])
		else:
			isolated += 1
		for i in range(1, ns.size()):
			assert_lte(CastleSites.flat(ns[i - 1].centre, c.centre), CastleSites.flat(ns[i].centre, c.centre), "nearest first")
	gut.p("joined pairs (both ways) %d; castles with no castle within 4 km: %d" % [joined, isolated])
	assert_gt(joined, _list.size(), "castles have roads to each other")


func test_every_farm_has_a_road_to_its_castle() -> void:
	var farms := 0
	for c in _list:
		var mine := _net.farms.farms_of(c)
		farms += mine.size()
		for f in mine:
			var r := _net.road_of_farm(f)
			assert_not_null(r)
			assert_eq(r.kind, RoadEdge.FARM)
			assert_true(_net.roads_of(c).has(r), "%s: the castle's road too" % f.id)
			assert_true(r.has_end(f.id) and r.has_end(c.id))
	assert_null(_net.road_of_farm(null))
	assert_gt(farms, 0)


func test_roads_end_past_the_gates_on_the_ground() -> void:
	for c in _list:
		var gate := _net.castle_gate(c)
		assert_almost_eq(gate.y, _shape.height_at(gate.x, gate.z), 0.001)
		assert_false(c.covers(gate.x, gate.z, CastleGround.ramp_size(c).x + RoadNet.GATE_CLEAR - 0.5), "%s: past the ramp" % c.id)
		var local := c.to_local(gate)
		var out: Vector3 = c.layout().gate_out
		assert_gt(Vector3(local.x, 0.0, local.z).normalized().dot(out), 0.99, "%s: out of the gate" % c.id)
		for f in _net.farms.farms_of(c):
			var fg := _net.farm_gate(f)
			assert_almost_eq(fg.y, _shape.height_at(fg.x, fg.z), 0.001)
			var fl := f.to_local(fg)
			assert_almost_eq(fl.x, 0.0, 0.01, "%s: straight out of the gate" % f.id)
			assert_almost_eq(fl.z, -f.footprint * 0.5 - f.ramp_size().x - RoadNet.GATE_CLEAR, 0.01, "%s: past the ramp" % f.id)
			var r := _net.road_of_farm(f)
			assert_eq(r.end_at(f.id), fg)
			assert_eq(r.end_at(f.id, true), gate)


func test_near_finds_roads_by_their_line() -> void:
	var r: RoadEdge = null
	for c in _list:
		for x in _net.roads_of(c):
			if x.kind == RoadEdge.CASTLE:
				r = x
				break
		if r != null:
			break
	if r == null:
		fail_test("no castle road")
		return
	var mid := (r.a_point + r.b_point) * 0.5
	assert_almost_eq(RoadNet.distance_to(r, mid), 0.0, 0.01)
	var found := _net.near(mid + Vector3(10.0, 0.0, 0.0), 30.0)
	assert_true(found.has(r), "found by a point beside its middle")
	for i in range(1, found.size()):
		assert_lte(RoadNet.distance_to(found[i - 1], mid), RoadNet.distance_to(found[i], mid) + 10.001, "nearest first")
	assert_false(_net.near(mid + Vector3(0.0, 0.0, 20000.0), 30.0).has(r))


func test_same_seed_same_roads() -> void:
	var castles := CastleSites.new(TerrainShape.new(1), BiomeSet.load_content())
	var again := RoadNet.new(FarmSites.new(castles))
	for c in _list.slice(0, 5):
		var a := _net.roads_of(c)
		var b := again.roads_of(castles.by_id(c.id))
		assert_eq(a.size(), b.size(), c.id)
		for i in mini(a.size(), b.size()):
			assert_eq(a[i].id, b[i].id)
			assert_eq(a[i].a_point, b[i].a_point)


## `prepare` spreads the slow lookups over calls and changes no result.
func test_prepare_in_pieces_gives_the_same_roads() -> void:
	var castles := CastleSites.new(_shape, BiomeSet.load_content())
	var net := RoadNet.new(FarmSites.new(castles))
	net.trees = AncientTreeSites.new(_shape, castles.biomes, castles)
	var at := _list[0].centre
	var rect := Rect2(at.x + 100.0, at.z, 64.0, 64.0)
	var calls := 0
	while not net.prepare(rect) and calls < 5000:
		calls += 1
	assert_between(calls, 2, 4999, "in pieces, and it ends")
	var ids := func(roads: Array[RoadEdge]) -> Array: return roads.map(func(r: RoadEdge) -> String: return String(r.id))
	var known := castles._cache.size()
	var ours := net.candidates(rect)
	for r in ours:
		net.request_route(r)
	assert_eq(castles._cache.size(), known, "nothing left to work out")
	assert_gt(ours.size(), 0)
	assert_eq(ids.call(ours), ids.call(_net.candidates(rect)))
	assert_true(net.prepare(rect), "stays ready")
	net.wait_all()

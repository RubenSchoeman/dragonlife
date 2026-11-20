extends GutTest
## RoadRoute: a road's way over the land. It runs from gate to gate on the
## ground, never through deep water, a castle or a farm yard, never up a
## cliff; the same from a worker as on the main thread; no way → no road.
## See docs/design/farms.md.

const SPAN := 2

var _shape: TerrainShape
var _farms: FarmSites
var _net: RoadNet
var _roads: Array[RoadEdge] = []


func before_all() -> void:
	_shape = TerrainShape.new(1)
	_farms = FarmSites.new(CastleSites.new(_shape, BiomeSet.load_content()))
	_net = RoadNet.new(_farms)
	var seen := {}
	for x in range(-SPAN, SPAN + 1):
		for z in range(-SPAN, SPAN + 1):
			var c := _farms.castles.site_of(Vector2i(x, z))
			if c == null:
				continue
			for r in _net.roads_of(c):
				if not seen.has(r.id):
					seen[r.id] = true
					_roads.append(r)
	var total_ms := 0.0
	var worst_ms := 0.0
	var cells := 0
	var none := 0
	var ratio := 0.0
	for r in _roads:
		_net.route_of(r)
		total_ms += r.route_ms
		worst_ms = maxf(worst_ms, r.route_ms)
		cells += r.route_cells
		if r.has_way():
			ratio += r.length() / maxf(r.span(), 1.0)
		else:
			none += 1
	var n := maxf(_roads.size(), 1.0)
	gut.p("%d roads, %d with no way; %.1f ms a road (worst %.1f), %d cells a road, way %.2f x straight" % [
			_roads.size(), none, total_ms / n, worst_ms, cells / int(n), ratio / maxf(n - none, 1.0)])


func test_every_farm_road_has_a_way_and_only_the_sea_stops_one() -> void:
	assert_gt(_roads.size(), 10)
	var ways := 0
	for r in _roads:
		if r.has_way():
			ways += 1
		elif r.kind == RoadEdge.FARM:
			fail_test("a farm road always has a way: %s" % r.describe())
		else:
			assert_gt(_deepest_on_line(r), 5.0, "no way only across deep water: %s" % r.describe())
	assert_gt(ways, _roads.size() / 2, "most roads are routed")


func test_way_runs_gate_to_gate_on_the_ground() -> void:
	for r in _roads:
		if not r.has_way():
			continue
		var pts := r.points
		assert_almost_eq(_flat(pts[0], r.a_point), 0.0, 0.01, "starts at a: %s" % r.id)
		assert_almost_eq(_flat(pts[pts.size() - 1], r.b_point), 0.0, 0.01, "ends at b: %s" % r.id)
		for i in pts.size():
			assert_almost_eq(pts[i].y, _shape.height_at(pts[i].x, pts[i].z), 0.01)
			if i > 0:
				assert_lte(_flat(pts[i - 1], pts[i]), RoadRoute.STEP + 0.01, "points close together")
		assert_gte(r.length(), r.span() - 0.1, "never shorter than the straight line")
		assert_lte(r.length(), r.span() * RoadRoute.COST_CAP, "never far longer")


func test_way_keeps_out_of_deep_water_yards_and_cliffs() -> void:
	for r in _roads:
		if not r.has_way():
			continue
		var router := RoadRoute.for_road(_shape, _farms, r.a_point, r.b_point)
		var wet := 0
		var in_site := 0
		var steep := 0
		var pts := r.points
		for i in pts.size():
			var p := pts[i]
			if _shape.water_depth_at(p.x, p.z) > RoadRoute.WADE + 0.3:
				wet += 1
			var near_end := _flat(p, r.a_point) < RoadRoute.END_CLEAR or _flat(p, r.b_point) < RoadRoute.END_CLEAR
			if not near_end:
				for c in router.castles:
					if c.covers(p.x, p.z):
						in_site += 1
				for f in router.farms:
					if f.covers(p.x, p.z):
						in_site += 1
			if i > 0:
				var run := maxf(_flat(pts[i - 1], p), 0.5)
				if absf(p.y - pts[i - 1].y) / run > RoadRoute.MAX_SLOPE * 1.5:
					steep += 1
		assert_eq(wet, 0, "no deep water on %s" % r.id)
		assert_eq(in_site, 0, "through no castle or yard: %s" % r.id)
		assert_eq(steep, 0, "no cliffs on %s" % r.id)


func test_goes_round_a_castle_in_the_way() -> void:
	var r := _longest_farm_road()
	assert_not_null(r)
	var mid := (r.a_point + r.b_point) * 0.5
	var block := CastleSite.new()
	block.centre = Vector3(mid.x, _shape.height_at(mid.x, mid.z), mid.z)
	block.footprint = 40.0
	var castles: Array[CastleSite] = [block]
	var router := RoadRoute.new(_shape, castles)
	var pts := router.route(r.a_point, r.b_point)
	assert_gt(pts.size(), 2)
	for p in pts:
		assert_false(block.covers(p.x, p.z), "keeps out of the castle")


func test_no_way_into_the_sea() -> void:
	var sea := _shape.find_water(Vector2.ZERO, 30.0)
	assert_ne(sea, Vector2.INF)
	var land := _shape.find_land(sea)
	var a := Vector3(land.x, _shape.height_at(land.x, land.y), land.y)
	var b := Vector3(sea.x, _shape.height_at(sea.x, sea.y), sea.y)
	var router := RoadRoute.new(_shape)
	assert_eq(router.route(a, b).size(), 0, "no road out to sea")


func test_worker_routes_the_same_way() -> void:
	var r := _longest_farm_road()
	var net := RoadNet.new(FarmSites.new(CastleSites.new(TerrainShape.new(1), BiomeSet.load_content())))
	var twin := net.by_id(r.id)
	assert_not_null(twin)
	net.request_route(twin)
	assert_true(net.is_routing())
	net.wait_all()
	assert_false(net.is_routing())
	assert_true(twin.routed)
	assert_eq(twin.points, r.points, "the same points from a worker")


func _longest_farm_road() -> RoadEdge:
	var best: RoadEdge = null
	for r in _roads:
		if r.kind == RoadEdge.FARM and r.has_way() and (best == null or r.span() > best.span()):
			best = r
	return best


func _deepest_on_line(r: RoadEdge) -> float:
	var deepest := 0.0
	for i in 200:
		var p := r.a_point.lerp(r.b_point, i / 199.0)
		deepest = maxf(deepest, _shape.water_depth_at(p.x, p.z))
	return deepest


static func _flat(p: Vector3, q: Vector3) -> float:
	return Vector2(p.x - q.x, p.z - q.z).length()

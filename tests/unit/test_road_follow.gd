extends GutTest
## Humans walking roads (RoadFollow): the line from either end, the
## nearest point and points along it, joining from off the road, keeping to
## it, going faster on it, stopping at its end (home there), seeing a dragon
## round where it is. A footman walks a real road of seed 1 over the
## terrain. See docs/design/farms.md, "As built — Phase 24".

const DT := 0.1

var _shape: TerrainShape
var _farm_road: RoadEdge


class ShapeGround extends CreatureTerrain:
	var shape: TerrainShape

	func _init(p_shape: TerrainShape) -> void:
		shape = p_shape

	func sample(x: float, z: float) -> Vector2:
		var h := shape.height_at(x, z)
		return Vector2(h, maxf(TerrainShape.SEA_LEVEL - h, 0.0))


func before_all() -> void:
	_shape = TerrainShape.new(1)
	var farms := FarmSites.new(CastleSites.new(_shape, BiomeSet.load_content()))
	var net := RoadNet.new(farms)
	var fort := farms.castles.site_of(Vector2i(-1, 0))
	for r in net.roads_of(fort):
		net.route_of(r)
		if r.has_way() and r.kind == RoadEdge.FARM:
			_farm_road = r
			break


func _footman(pos: Vector3) -> Creature:
	var c := Creature.new(7, HumanDef.by_id(&"footman"), 1.0, pos)
	c.think_in = 0.0
	return c


## A flat road: 40 m east, then 40 m north (−z).
func _l_edge() -> RoadEdge:
	var r := RoadEdge.new()
	r.id = &"p|q"
	r.kind = RoadEdge.FARM
	r.a = &"p"
	r.b = &"q"
	r.a_foot = Vector3(0, 0, 0)
	r.a_point = Vector3(3, 0, 0)
	r.points = PackedVector3Array([Vector3(3, 0, 0), Vector3(20, 0, 0), Vector3(40, 0, 0), Vector3(40, 0, -20)])
	r.b_point = Vector3(40, 0, -20)
	r.b_foot = Vector3(40, 0, -40)
	r.routed = true
	return r


## Walks `c` with its brain and CreatureMotion until it is off its road or
## `seconds` pass; gives {time, worst (m off the line once on it), speeds}.
func _walk(c: Creature, ground: CreatureTerrain, seconds: float) -> Dictionary:
	var line := c.road
	var s := CreatureSenses.new()
	var t := 0.0
	var worst := 0.0
	var joined := false
	var on_speeds: Array[float] = []
	while t < seconds and RoadFollow.is_on_trip(c):
		c.think_in -= DT
		if c.think_in <= 0.0:
			HumanBrain.think(c, s, CreatureBrain.THINK_INTERVAL)
			c.think_in = CreatureBrain.THINK_INTERVAL
		CreatureMotion.step(c, ground, DT)
		var off := RoadNet.distance_to_line(line, c.position)
		joined = joined or off < 1.0
		if joined:
			worst = maxf(worst, off)
			on_speeds.append(c.speed)
		t += DT
	return {"time": t, "worst": worst, "speeds": on_speeds}


func test_line_from_either_end() -> void:
	var r := _l_edge()
	var fwd := RoadFollow.line_from(r, &"p")
	var back := RoadFollow.line_from(r, &"q")
	assert_eq(fwd[0], r.a_foot)
	assert_eq(fwd[fwd.size() - 1], r.b_foot)
	assert_eq(back[0], r.b_foot)
	assert_eq(back[back.size() - 1], r.a_foot)
	assert_eq(RoadFollow.line_from(r, &"x").size(), 0, "Not an end of it")
	r.points = PackedVector3Array()
	assert_eq(RoadFollow.line_from(r, &"p").size(), 0, "No way")
	assert_false(RoadFollow.start(_footman(Vector3.ZERO), r, &"p"), "Cannot set off on a road with no way")


func test_nearest_and_along() -> void:
	var line := RoadFollow.line_from(_l_edge(), &"p")
	var n := RoadFollow.nearest(line, Vector3(10, 0, 2))
	assert_eq(int(n.x), 1)
	assert_almost_eq(n.z, 2.0, 0.001)
	assert_almost_eq(RoadFollow.left_along(line, 0, 0.0), 80.0, 0.001)
	assert_almost_eq(RoadFollow.point_along(line, 0, 0.0, 45.0), Vector3(40, 0, -5), Vector3.ONE * 0.001)
	assert_eq(RoadFollow.point_along(line, 0, 0.0, 500.0), line[line.size() - 1], "Past the end: the end")
	# Searching only later segments finds the corner's other side.
	assert_eq(int(RoadFollow.nearest(line, Vector3(10, 0, 2), 3).x), 3)


func test_joins_from_off_the_road_first() -> void:
	var c := _footman(Vector3(10, 0, 15))
	assert_true(RoadFollow.start(c, _l_edge(), &"p"))
	var s := RoadFollow.steer(c)
	assert_gt(s.off, RoadFollow.JOIN)
	assert_false(s.on)
	assert_almost_eq(s.target, Vector3(10, 0, 0), Vector3.ONE * 0.01, "Straight onto the road")
	c.position = Vector3(10, 0, 0.5)
	s = RoadFollow.steer(c)
	assert_true(s.on)
	assert_almost_eq(s.target, Vector3(10 + RoadFollow.LOOK_AHEAD, 0, 0), Vector3.ONE * 0.01, "Then ahead along it")


func test_walks_the_road_faster_and_stops_at_its_end() -> void:
	var c := _footman(Vector3(0, 0, 0))
	RoadFollow.start(c, _l_edge(), &"p")
	var h := c.def as HumanDef
	assert_almost_eq(h.road_speed, 1.2, 0.001)
	var w := _walk(c, CreatureTerrain.new(), 200.0)
	assert_false(RoadFollow.is_on_trip(c), "Arrived (%.1f s)" % w.time)
	assert_lt(c.position.distance_to(Vector3(40, 0, -40)), RoadFollow.ARRIVED + 0.5)
	assert_eq(c.home, Vector3(40, 0, -40), "Its home is the road's end")
	assert_eq(c.road_id, &"")
	assert_lt(w.worst, 1.3, "Kept to the road (worst %.2f m off)" % w.worst)
	var top := 0.0
	for v: float in w.speeds:
		top = maxf(top, v)
	assert_almost_eq(top, h.walk_speed * h.road_speed, 0.05, "Walks × road_speed on the road")
	# 80 m at 1.68 m/s, turning a corner: under a minute.
	assert_lt(w.time, 80.0 / (h.walk_speed * h.road_speed) + 6.0)
	# Then it stays round there.
	HumanBrain.think(c, CreatureSenses.new(), CreatureBrain.THINK_INTERVAL)
	assert_true(c.state == Creature.State.IDLE or c.state == Creature.State.PATROL)


func test_runs_when_sent_running() -> void:
	var c := _footman(Vector3(0, 0, 0))
	RoadFollow.start(c, _l_edge(), &"p", true)
	assert_almost_eq(RoadFollow.speed(c, true), c.def.run_speed * 1.2, 0.001)
	assert_almost_eq(RoadFollow.speed(c, false), c.def.run_speed, 0.001)
	c.tired = 1.0
	assert_almost_eq(RoadFollow.speed(c, true), c.def.walk_speed * 1.2, 0.001, "Tired: walks")
	c.tired = 0.0
	var w := _walk(c, CreatureTerrain.new(), 100.0)
	assert_false(RoadFollow.is_on_trip(c))
	assert_lt(w.time, 80.0 / c.def.run_speed + 4.0, "Ran it (%.1f s)" % w.time)


func test_sees_a_dragon_round_where_it_walks() -> void:
	var c := _footman(Vector3(0, 0, 0))
	c.home = Vector3(-500, 0, 0)
	var s := CreatureSenses.new()
	s.dragon_dist = 40.0
	s.dragon_pos = Vector3(0, 0, -40)
	s.dragon_length = HumanBrain.ADULT_LENGTH
	assert_false(HumanBrain.sees(c, s), "Far from home, not on a road: not its business")
	RoadFollow.start(c, _l_edge(), &"p")
	assert_true(HumanBrain.sees(c, s), "On a road: round where it is")


func test_fights_then_walks_on() -> void:
	var c := _footman(Vector3(10, 0, 0))
	RoadFollow.start(c, _l_edge(), &"p")
	var s := CreatureSenses.new()
	s.dragon_id = 3
	s.dragon_dist = 20.0
	s.dragon_pos = Vector3(10, 0, -20)
	s.dragon_length = HumanBrain.ADULT_LENGTH
	HumanBrain.think(c, s, CreatureBrain.THINK_INTERVAL)
	assert_eq(c.state, Creature.State.ALERT, "Stops and shouts")
	assert_true(RoadFollow.is_on_trip(c), "Still on its trip")
	HumanBrain.think(c, CreatureSenses.new(), CreatureBrain.THINK_INTERVAL)
	assert_eq(c.state, Creature.State.PATROL)
	assert_gt(c.want_dir.x, 0.9, "Walks on east along the road")


func test_footman_walks_a_real_road() -> void:
	assert_not_null(_farm_road, "Seed 1's fort has a farm road")
	var c := _footman(_farm_road.a_foot)
	assert_true(RoadFollow.start(c, _farm_road, _farm_road.a))
	var length := RoadFollow.left_along(c.road, 0, 0.0)
	var h := c.def as HumanDef
	var w := _walk(c, ShapeGround.new(_shape), length / h.walk_speed * 2.0)
	assert_false(RoadFollow.is_on_trip(c), "Walked %.0f m of road in %.0f s" % [length, w.time])
	assert_lt(w.time, length / (h.walk_speed * h.road_speed) * 1.25)
	assert_lt(w.worst, _farm_road.width() * 0.5 + RoadFollow.MARGIN, "Kept on it (worst %.2f m off)" % w.worst)
	gut.p("road %s: %.0f m in %.0f s, worst %.2f m off" % [_farm_road.id, length, w.time, w.worst])

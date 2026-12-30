extends GutTest
## Road ribbons (RoadMeshes, RoadView, RoadLayer) and plants kept off roads
## (FloraScatter). The ribbon lies just over the ground, faces up, leaves
## out dug steps; the layer builds pieces in draw range and frees them
## past it; no plant stands on a road and plant indexes do not move.
## See docs/design/farms.md.

var _shape: TerrainShape
var _farms: FarmSites
var _net: RoadNet
var _farm_road: RoadEdge
var _castle_road: RoadEdge


func before_all() -> void:
	_shape = TerrainShape.new(1)
	_farms = FarmSites.new(CastleSites.new(_shape, BiomeSet.load_content()))
	_net = RoadNet.new(_farms)
	var fort := _farms.castles.site_of(Vector2i(-1, 0))
	for r in _net.roads_of(fort):
		_net.route_of(r)
		if r.has_way():
			if r.kind == RoadEdge.FARM and _farm_road == null:
				_farm_road = r
			elif r.kind == RoadEdge.CASTLE and _castle_road == null:
				_castle_road = r


func test_samples_are_even_and_keep_the_ends() -> void:
	var line := _farm_road.drawn_line()
	var pts := RoadMeshes.samples(line)
	assert_gt(pts.size(), 10)
	assert_almost_eq(pts[0], Vector2(line[0].x, line[0].z), Vector2.ONE * 0.001)
	var last := line[line.size() - 1]
	assert_almost_eq(pts[pts.size() - 1], Vector2(last.x, last.z), Vector2.ONE * 0.001)
	for i in pts.size() - 1:
		assert_lte(pts[i].distance_to(pts[i + 1]), RoadMeshes.STEP + 0.01)
		assert_gt(pts[i].distance_to(pts[i + 1]), 0.1)


func test_drawn_line_runs_from_ramp_foot_to_ramp_foot() -> void:
	var line := _farm_road.drawn_line()
	assert_eq(line[0], _farm_road.a_foot)
	assert_eq(line[line.size() - 1], _farm_road.b_foot)
	assert_almost_eq(_flat(_farm_road.a_foot, _farm_road.a_point), RoadNet.GATE_CLEAR, 0.01)
	assert_eq(_farm_road.width(), RoadEdge.FARM_WIDTH)
	assert_eq(_castle_road.width(), RoadEdge.CASTLE_WIDTH)


func test_ribbon_lies_on_the_ground_facing_up() -> void:
	for r: RoadEdge in [_farm_road, _castle_road]:
		var pts := RoadMeshes.samples(r.drawn_line())
		var origin := Vector3(pts[0].x, 0.0, pts[0].y)
		var t := Time.get_ticks_usec()
		var mesh := RoadMeshes.build(pts, 0, r.width(), RoadMeshes.color_of(r), _shape, origin)
		gut.p("a piece built in %.2f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
		assert_not_null(mesh)
		var arrays := mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var steps := RoadMeshes.piece_range(pts.size(), 0)
		assert_eq(verts.size(), (steps.y - steps.x) * 18, "three quads a step")
		var worst := 0.0
		for i in verts.size():
			var v := verts[i] + origin
			var over := v.y - _shape.height_at(v.x, v.z)
			assert_between(over, -RoadMeshes.VERGE_SINK - 0.01, RoadMeshes.LIFT + 0.01)
			worst = maxf(worst, absf(over))
			assert_gt(normals[i].y, 0.0, "faces up")
		gut.p("%s: %d vertices, at most %.2f m off the ground" % [r.id, verts.size(), worst])


func test_pieces_cover_the_road() -> void:
	var pts := RoadMeshes.samples(_castle_road.drawn_line())
	var n := RoadMeshes.piece_count(pts.size())
	assert_gt(n, 1)
	assert_eq(RoadMeshes.piece_range(pts.size(), 0).x, 0)
	assert_eq(RoadMeshes.piece_range(pts.size(), n - 1).y, pts.size() - 1)
	for i in n - 1:
		assert_eq(RoadMeshes.piece_range(pts.size(), i).y, RoadMeshes.piece_range(pts.size(), i + 1).x, "pieces join")
	for k in pts.size():
		var inside := false
		for i in n:
			if RoadMeshes.piece_bounds(pts, i, 0.01).has_point(pts[k]):
				inside = true
		assert_true(inside)


func test_dug_steps_are_left_out() -> void:
	var pts := RoadMeshes.samples(_farm_road.drawn_line())
	var origin := Vector3(pts[0].x, 0.0, pts[0].y)
	var whole := RoadMeshes.build(pts, 0, _farm_road.width(), Color.WHITE, _shape, origin)
	var mid := pts[20]
	var log := EditLog.new()
	var op := DigOp.remove_sphere(Vector3(mid.x, _shape.height_at(mid.x, mid.y), mid.y), 3.0)
	log.add(op)
	var dug := RoadMeshes.build(pts, 0, _farm_road.width(), Color.WHITE, _shape, origin, log)
	var before: PackedVector3Array = whole.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var after: PackedVector3Array = dug.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_lt(after.size(), before.size(), "steps over the hole are gone")
	for v in after:
		var w := v + origin
		assert_gt(Vector2(w.x - op.center.x, w.z - op.center.z).length(), op.radius - 1.0, "nothing drawn over the hole")
	# A hole over the whole piece: nothing to draw.
	var all := EditLog.new()
	for k in range(0, RoadMeshes.piece_range(pts.size(), 0).y + 1, 4):
		all.add(DigOp.remove_sphere(Vector3(pts[k].x, _shape.height_at(pts[k].x, pts[k].y), pts[k].y), 6.0))
	assert_null(RoadMeshes.build(pts, 0, _farm_road.width(), Color.WHITE, _shape, origin, all))


func test_candidates_hold_every_road_through_a_rect() -> void:
	for r: RoadEdge in [_farm_road, _castle_road]:
		for k in range(0, r.points.size(), 7):
			var p: Vector3 = r.points[k]
			var found := _net.candidates(Rect2(p.x - 5.0, p.z - 5.0, 10.0, 10.0))
			assert_true(found.has(r), "%s found at point %d" % [r.id, k])
	assert_true(_net.near(_castle_road.points[_castle_road.points.size() / 2], 5.0).has(_castle_road), "near uses the way")
	var far := _net.candidates(Rect2(90000.0, 90000.0, 10.0, 10.0))
	assert_false(far.has(_farm_road) or far.has(_castle_road), "not far away")


func test_no_plant_on_a_road_and_indexes_kept() -> void:
	var biomes := BiomeSet.load_content()
	var flora := FloraSet.load_content(biomes)
	var cells := {}
	for p in _farm_road.points:
		cells[FloraScatter.cell_of(p.x, p.z)] = true
	var gone := 0
	var kept := 0
	for cell: Vector2i in cells:
		var castles := FloraScatter.castles_for(_farms.castles, cell)
		var farms := FloraScatter.farms_for(_farms, cell)
		var roads := FloraScatter.roads_for(_net, cell, true)
		assert_true(roads.has(_farm_road))
		var with_roads := FloraScatter.scatter(_shape, biomes, flora, flora.all(), cell, castles, farms, roads)
		var without := FloraScatter.scatter(_shape, biomes, flora, flora.all(), cell, castles, farms)
		assert_eq(with_roads.keys(), without.keys())
		for id: StringName in with_roads:
			var a: PackedFloat32Array = with_roads[id]
			var b: PackedFloat32Array = without[id]
			assert_eq(a.size(), b.size(), "the same plants, the same indexes")
			for i in range(0, a.size(), FloraScatter.STRIDE):
				var at := Vector3(a[i], a[i + 1], a[i + 2])
				var d := RoadNet.distance_to_line(_farm_road.drawn_line(), at)
				if a[i + 4] <= 0.0:
					gone += 1
					assert_lte(d, _farm_road.width() * 0.5 + RoadMeshes.VERGE + FloraScatter.ROAD_MARGIN
							+ FloraScatter._trunk_extra(flora.get_by_id(id), flora.get_by_id(id).scale_max) + 0.01)
				else:
					kept += 1
					if d < _farm_road.width() * 0.5 + RoadMeshes.VERGE:
						fail_test("%s on the road at %s" % [id, at])
	gut.p("%d cells: %d plants kept off the road, %d kept" % [cells.size(), gone, kept])
	assert_gt(gone, 0, "the road went through plants")


func test_finder_skips_plants_on_a_road() -> void:
	var biomes := BiomeSet.load_content()
	var flora := FloraSet.load_content(biomes)
	var finder := FloraFinder.new(_shape, biomes, flora, func(_d: FloraDef) -> bool: return true)
	finder.castles = _farms.castles
	finder.farms = _farms
	finder.roads = _net
	var near := 0
	for p in _farm_road.points:
		for plant in finder.within(p, 1.0):
			fail_test("a plant on the road: %s" % plant)
		near += finder.within(p, 12.0).size()
	assert_gt(near, 0, "plants beside the road are found")


func test_layer_draws_in_range_and_frees_past_it() -> void:
	var layer := RoadLayer.new(_net, _shape)
	add_child_autofree(layer)
	var eye := _farm_road.points[_farm_road.points.size() / 2] + Vector3(0.0, 30.0, 0.0)
	layer.update(eye, -1)
	_net.wait_all()
	layer.update(eye, -1)
	var view := layer.view_of(_farm_road.id)
	assert_not_null(view, "the farm road is drawn")
	assert_eq(view.built_count(), view.piece_count(), "a short road is all in range")
	assert_gt(layer.piece_count(), 0)
	var castle_view := layer.view_of(_castle_road.id)
	if castle_view != null:
		assert_lt(castle_view.built_count(), castle_view.piece_count() + 1)
	# A dig on the road rebuilds the piece there.
	var p := _farm_road.points[2]
	var node_before := view.piece_node(0)
	view.on_edit(DigOp.remove_sphere(p, 2.0))
	assert_ne(view.piece_node(0), node_before, "rebuilt")
	# Far away: everything freed.
	layer.update(eye + Vector3(30000.0, 0.0, 0.0), -1)
	assert_eq(layer.view_count(), 0)
	assert_eq(layer.piece_count(), 0)


func test_budget_limits_pieces_built_a_check() -> void:
	var layer := RoadLayer.new(_net, _shape)
	add_child_autofree(layer)
	var eye := _castle_road.points[_castle_road.points.size() / 2]
	layer.update(eye, 0)  # only asks for the routes
	_net.wait_all()
	assert_eq(layer.piece_count(), 0)
	layer.update(eye, 2)
	assert_eq(layer.piece_count(), 2, "two pieces a check")
	layer.update(eye, 2)
	assert_eq(layer.piece_count(), 4)
	assert_false(layer.is_settled(), "more pieces wait")
	layer.build_missing(-1)
	assert_true(layer.is_settled())


static func _flat(p: Vector3, q: Vector3) -> float:
	return Vector2(p.x - q.x, p.z - q.z).length()

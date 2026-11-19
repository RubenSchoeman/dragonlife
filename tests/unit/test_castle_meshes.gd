extends GutTest
## CastleMeshes (look and solid shape), CastleLayer's range choice and
## FloraScatter skipping castle footprints. See docs/design/castles.md.

var _shape: TerrainShape
var _biomes: BiomeSet
var _sites: CastleSites
var _real: CastleSite


func before_all() -> void:
	_shape = TerrainShape.new(1)
	_biomes = BiomeSet.load_content()
	_sites = CastleSites.new(_shape, _biomes, [], Territories.new(_shape, _biomes, [], []))
	for x in range(-2, 3):
		for z in range(-2, 3):
			if _real == null:
				_real = _sites.site_of(Vector2i(x, z))
	assert_not_null(_real, "a castle near the middle of seed 1")


## A castle site with no terrain under it: ground 3 m below its top.
func _site(style: StringName, layout_seed: int) -> CastleSite:
	var s := CastleSite.new()
	s.def = CastleDef.by_id(style)
	s.id = &"0_0"
	s.footprint = s.def.footprint
	s.layout_seed = layout_seed
	s.centre = Vector3(10.0, 20.0, -5.0)
	s.base = 20.0
	s.ground_high = 19.7
	s.ground_low = 17.0
	s.yaw = 0.7
	return s


func _styles() -> Array[StringName]:
	var out: Array[StringName] = []
	for def: CastleDef in ContentRegistry.all("castles"):
		out.append(def.id)
	return out


func test_plinth_reaches_below_the_ground() -> void:
	var s := _site(&"castle", 3)
	var p := CastleMeshes.plinth_box(s)
	assert_almost_eq(p.end.y, 0.0, 0.001, "top at the plinth's top")
	assert_almost_eq(p.position.y, -(s.base - s.ground_low) - CastleMeshes.PLINTH_SINK, 0.001)
	assert_almost_eq(p.size.x, s.footprint, 0.001)
	assert_almost_eq(p.size.z, s.footprint, 0.001)


func test_collision_is_the_plinth_and_every_box() -> void:
	for style in _styles():
		var s := _site(style, 5)
		var boxes := CastleMeshes.collision_boxes(s)
		assert_eq(boxes.size(), 1 + s.layout().all_boxes().size(), "%s: plinth plus the layout's boxes" % style)
		var half := s.footprint * 0.5 + 0.001
		for b in boxes:
			assert_true(b.position.x >= -half and b.end.x <= half and b.position.z >= -half and b.end.z <= half,
					"%s: inside the footprint" % style)
		assert_eq(CastleMeshes.collision_hulls(s).size(), 2, "%s: the gate ramp and the keep's roof" % style)


func test_rubble_is_low_inside_and_fixed() -> void:
	for style in _styles():
		var s := _site(style, 9)
		for seg in s.layout().segments:
			var r := CastleMeshes.rubble_boxes(seg, s.layout_seed)
			assert_gt(r.size(), 1, "a heap")
			var top := 0.0
			for b in r:
				assert_true(b.position.x >= seg.bounds.position.x - 0.001 and b.end.x <= seg.bounds.end.x + 0.001
						and b.position.z >= seg.bounds.position.z - 0.001 and b.end.z <= seg.bounds.end.z + 0.001,
						"%s %s %d: within its ground" % [style, seg.kind, seg.index])
				assert_gte(b.position.y, 0.0)
				top = maxf(top, b.end.y)
			assert_lte(top, minf(seg.top() * CastleMeshes.RUBBLE_HEIGHT, CastleMeshes.RUBBLE_MAX) + 0.001, "low")
			assert_eq(CastleMeshes.rubble_boxes(seg, s.layout_seed), r, "the same every time")


func test_broken_segments_turn_to_rubble() -> void:
	var s := _site(&"castle", 2)
	var keep: CastleSegment = s.layout().of_kind(&"keep")[0]
	var wall: CastleSegment = s.layout().of_kind(&"wall")[0]
	var broken := {keep.index: true, wall.index: true}
	var boxes := CastleMeshes.collision_boxes(s, broken)
	var expected := 1 + s.layout().all_boxes().size() - 2 \
			+ CastleMeshes.rubble_boxes(keep, s.layout_seed).size() + CastleMeshes.rubble_boxes(wall, s.layout_seed).size()
	assert_eq(boxes.size(), expected)
	assert_eq(CastleMeshes.collision_hulls(s, broken).size(), 1, "no roof on a broken keep (the ramp stays)")
	var keep_top := 0.0
	for b in boxes:
		if keep.bounds.grow(0.01).encloses(b):
			keep_top = maxf(keep_top, b.end.y)
	assert_lte(keep_top, CastleMeshes.RUBBLE_MAX + 0.001, "the keep is a low heap")


func test_mesh_fits_the_castle() -> void:
	for style in _styles():
		var s := _site(style, 4)
		var mesh := CastleMeshes.build(s)
		assert_eq(mesh.get_surface_count(), 1)
		var aabb := mesh.get_aabb()
		var half := s.footprint * 0.5 + CastleGround.ramp_size(s).x + 0.1
		assert_true(aabb.position.x >= -half and aabb.end.x <= half and aabb.position.z >= -half and aabb.end.z <= half,
				"%s: inside the footprint and the gate ramp (%s)" % [style, aabb])
		var keep: CastleSegment = s.layout().of_kind(&"keep")[0]
		var roof := CastleMeshes.roof_points(keep)[4].y
		assert_almost_eq(aabb.end.y, maxf(roof, s.def.tower_height + CastleMeshes.MERLON.y), 0.01, "%s: as high as the roof" % style)
		var tris := mesh.surface_get_array_len(0) / 3
		gut.p("%s: %d triangles" % [style, tris])
		assert_lt(tris, 12000, "a cheap mesh")
		var ruined := {}
		for seg in s.layout().segments:
			ruined[seg.index] = true
		assert_lte(CastleMeshes.build(s, ruined).get_aabb().end.y, CastleMeshes.RUBBLE_MAX + 0.01, "%s: all rubble" % style)


func test_gate_ramp_runs_from_the_gate_down_to_the_ground() -> void:
	for style in _styles():
		var s := _site(style, 2)
		var p := CastleMeshes.ramp_points(s)
		var l := s.layout()
		var size := CastleGround.ramp_size(s)
		assert_almost_eq(size.y, s.base - s.ground_low, 0.001, "%s: falls to the lowest ground" % style)
		assert_lte(size.y / size.x, CastleGround.RAMP_SLOPE + 0.001, "%s: gentle enough to walk" % style)
		assert_almost_eq(p[0].y, 0.0, 0.001, "%s: starts at the plinth's top" % style)
		assert_almost_eq(p[2].y, -size.y, 0.001, "%s: ends at the ground" % style)
		assert_gt(((p[2] + p[3]) * 0.5).dot(l.gate_out), ((p[0] + p[1]) * 0.5).dot(l.gate_out), "%s: runs outward" % style)
		assert_almost_eq(((p[0] + p[1]) * 0.5).dot(l.gate_out), s.footprint * 0.5, 0.001, "%s: from the gate's face" % style)


func test_faces_point_outward() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0xFFFFFFFF)  # flat, as CastleMeshes.build
	var box := AABB(Vector3(1, 2, 3), Vector3(2, 5, 1))
	CastleMeshes._box(st, box, Color.GRAY, true)
	var arrays := st.commit_to_arrays()
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	assert_eq(v.size(), 36)
	# Godot's front faces wind clockwise seen from the front: (b - a) x (c - a)
	# points into the box, and the normal generated from it points out.
	st.generate_normals()
	var normals: PackedVector3Array = st.commit_to_arrays()[Mesh.ARRAY_NORMAL]
	for i in range(0, v.size(), 3):
		var winding := (v[i + 1] - v[i]).cross(v[i + 2] - v[i])
		var mid := (v[i] + v[i + 1] + v[i + 2]) / 3.0
		assert_lt(winding.dot(mid - box.get_center()), 0.0, "triangle %d winds clockwise from outside" % (i / 3))
		assert_gt(normals[i].dot(mid - box.get_center()), 0.0, "triangle %d normal points out" % (i / 3))


func test_touching_finds_castles_near_a_rect() -> void:
	var c := Vector2(_real.centre.x, _real.centre.z)
	var on := _sites.touching(Rect2(c - Vector2(5, 5), Vector2(10, 10)))
	assert_true(on.has(_real), "over the castle")
	var edge := c + Vector2(_real.footprint * 0.5 + 1.0, 0.0).rotated(_real.yaw)
	assert_true(_sites.touching(Rect2(edge, Vector2(1, 1)), 3.0).has(_real), "just past its edge, with a margin")
	assert_false(_sites.touching(Rect2(c + Vector2(300, 300), Vector2(64, 64))).has(_real), "300 m off")


func test_no_plants_on_a_castle() -> void:
	var flora := FloraSet.load_content(_biomes)
	# A synthetic castle over a cell that has plants.
	for cx in range(-20, 20):
		var cell := Vector2i(cx, cx * 3 % 17)
		var plants := FloraScatter.scatter(_shape, _biomes, flora, flora.all(), cell)
		var count := _count(plants)
		if count < 10:
			continue
		var s := _site(&"castle", 1)
		s.centre = Vector3((cell.x + 0.5) * FloraScatter.CELL, 0.0, (cell.y + 0.5) * FloraScatter.CELL)
		var on: Array[CastleSite] = [s]
		var kept := FloraScatter.scatter(_shape, _biomes, flora, flora.all(), cell, on)
		assert_lt(_count(kept), count, "fewer plants")
		for id: StringName in kept:
			var arr: PackedFloat32Array = kept[id]
			for i in range(0, arr.size(), FloraScatter.STRIDE):
				assert_false(s.covers(arr[i], arr[i + 2], FloraScatter.CASTLE_MARGIN), "no %s on the castle" % id)
		return
	fail_test("no cell with plants found")


func test_castles_for_a_flora_cell() -> void:
	var cell := FloraScatter.cell_of(_real.centre.x, _real.centre.z)
	assert_true(FloraScatter.castles_for(_sites, cell).has(_real))
	assert_eq(FloraScatter.castles_for(null, cell).size(), 0, "no castles")


func test_layer_draws_near_the_eye_and_solidifies_near_viewers() -> void:
	var c := _real.centre
	var none: Array[Vector3] = []
	var drawn := CastleLayer.wanted_views(_sites, none, c + Vector3(1000, 0, 0), 500.0, 1800.0, 0.0)
	assert_eq(drawn.get(_real.id), true, "drawn 1 km from the eye")
	var solid: Array[Vector3] = [c + Vector3(0, 0, 300)]
	var only_solid := CastleLayer.wanted_views(_sites, solid, Vector3.INF, 500.0, 1800.0, 0.0)
	assert_eq(only_solid.get(_real.id), false, "solid near a viewer, not drawn without an eye")
	var far: Array[Vector3] = [c + Vector3(0, 0, 700)]
	assert_false(CastleLayer.wanted_views(_sites, far, Vector3.INF, 500.0, 1800.0, 0.0).has(_real.id), "not past the range")
	assert_true(CastleLayer.wanted_views(_sites, far, Vector3.INF, 500.0, 1800.0, 250.0).has(_real.id), "kept with slack")


func _count(plants: Dictionary) -> int:
	var n := 0
	for id: StringName in plants:
		n += (plants[id] as PackedFloat32Array).size() / FloraScatter.STRIDE
	return n

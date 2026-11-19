extends GutTest
## FarmMeshes, FarmView and FarmLayer, and plants kept off farms: the
## terrace reaches the ground, collision is the terrace, ramp, roofs and
## every box, faces point out, plots lie on the ground, no plant stands on a
## yard, ramp or plot, and the layer makes farms near viewers and draws them
## near the eye. See docs/design/farms.md.

var _shape: TerrainShape
var _biomes: BiomeSet
var _castles: CastleSites
var _sites: FarmSites
var _farms: Array[FarmSite] = []


func before_all() -> void:
	_shape = TerrainShape.new(1)
	_biomes = BiomeSet.load_content()
	_castles = CastleSites.new(_shape, _biomes)
	_sites = FarmSites.new(_castles)
	var styles := {}
	for c in _castles.near(Vector3.ZERO, CastleSites.CELL * 3.0):
		for f in _sites.farms_of(c):
			if not styles.has(f.def.id):
				styles[f.def.id] = true
				_farms.append(f)
	gut.p("farms looked at: %s" % ", ".join(_farms.map(func(f: FarmSite) -> String: return "%s %s" % [f.def.id, f.id])))


func test_a_farm_of_every_style() -> void:
	assert_eq(_farms.size(), ContentRegistry.all("farms").size())


func test_terrace_reaches_below_the_ground_and_collision_has_everything() -> void:
	for f in _farms:
		var t := FarmMeshes.terrace_box(f)
		assert_almost_eq(t.end.y, 0.0, 0.001, "%s: top at the yard" % f.id)
		assert_lt(f.base + t.position.y, f.ground_low, "%s: reaches into the ground" % f.id)
		var boxes := FarmMeshes.collision_boxes(f)
		assert_eq(boxes.size(), 1 + f.layout().all_boxes().size())
		assert_eq(FarmMeshes.collision_hulls(f).size(), 3, "%s: ramp and two roofs" % f.id)


func test_ramp_runs_from_the_gate_down_and_out() -> void:
	for f in _farms:
		var p := FarmMeshes.ramp_points(f)
		var size := f.ramp_size()
		assert_between(size.x, FarmSite.RAMP_MIN, FarmSite.RAMP_MAX)
		assert_almost_eq(p[0].z, -f.footprint * 0.5, 0.001, "%s: starts at the front" % f.id)
		assert_almost_eq(p[2].z, -f.footprint * 0.5 - size.x, 0.001, "%s: runs out" % f.id)
		assert_almost_eq(p[2].y, -size.y, 0.001, "%s: falls to the lowest ground" % f.id)
		assert_gt(absf(p[0].x) * 2.0, f.def.gate_width, "%s: wider than the gate" % f.id)
		assert_true(f.on_ramp(Vector2(0.0, -f.footprint * 0.5 - size.x * 0.5)))
		assert_false(f.on_ramp(Vector2(0.0, -f.footprint * 0.5 - size.x - 1.0)))
		assert_false(f.on_ramp(Vector2(f.def.gate_width, -f.footprint * 0.5 - 1.0)))


func test_mesh_builds_and_plots_lie_on_the_ground() -> void:
	for f in _farms:
		var plots := _sites.plots_of(f)
		var started := Time.get_ticks_usec()
		var mesh := FarmMeshes.build(f, plots, _shape)
		var ms := (Time.get_ticks_usec() - started) / 1000.0
		var v: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		gut.p("%s %s: %d triangles, %d plots, %.1f ms" % [f.def.id, f.id, v.size() / 3, plots.size(), ms])
		assert_gt(v.size(), 300)
		var reach := _sites.reach() + 1.0
		var top := 0.0
		for p in v:
			assert_lte(maxf(absf(p.x), absf(p.z)), reach, "%s: inside its reach" % f.id)
			top = maxf(top, p.y)
		assert_lt(top, f.def.barn_size.y + f.def.barn_size.x * FarmMeshes.ROOF_PITCH + 1.0, "%s: nothing higher than the barn's roof" % f.id)
		# Each plot's corners on the ground (a little over it).
		var xf := f.transform()
		for plot in plots:
			var corner := plot.local + Vector3(plot.size * 0.5, 0.0, plot.size * 0.5)
			var w := xf * corner
			var ground := _shape.height_at(w.x, w.z) - f.base + FarmMeshes.PLOT_LIFT
			var found := false
			for p in v:
				if absf(p.x - corner.x) < 0.01 and absf(p.z - corner.z) < 0.01:
					assert_almost_eq(p.y, ground, 0.01, "%s plot %d: on the ground" % [f.id, plot.index])
					found = true
					break
			assert_true(found, "%s plot %d drawn" % [f.id, plot.index])
		assert_eq(FarmMeshes.build(f).surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() < v.size(), plots.size() > 0, "no shape: no plots")


func test_roof_faces_point_outward() -> void:
	for size: Vector3 in [Vector3(8, 3, 6), Vector3(6, 3, 9)]:
		var seg := CastleSegment.new()
		seg.bounds = AABB(Vector3(1, 0, 2), size)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(0xFFFFFFFF)
		FarmMeshes._roof(st, FarmMeshes.roof_points(seg), Color.RED, Color.WHITE)
		st.generate_normals()
		var arrays := st.commit_to_arrays()
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		assert_eq(v.size(), 24, "two slopes, underside and two gables")
		var rise := minf(size.x, size.z) * FarmMeshes.ROOF_PITCH
		var c := seg.bounds.get_center()
		c.y = size.y + rise * 0.1
		for i in range(0, v.size(), 3):
			var mid := (v[i] + v[i + 1] + v[i + 2]) / 3.0
			assert_gt(n[i].dot(mid - c), 0.0, "%s triangle %d faces out" % [size, i / 3])


func test_no_plants_on_a_yard_ramp_or_plot() -> void:
	var flora := FloraSet.load_content(_biomes)
	var checked := 0
	for f in _farms:
		var plots := _sites.plots_of(f)
		var c := FloraScatter.cell_of(f.centre.x, f.centre.z)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var cell := c + Vector2i(dx, dz)
				var on := FloraScatter.farms_for(_sites, cell)
				var all := FloraScatter.scatter(_shape, _biomes, flora, flora.all(), cell)
				var kept := FloraScatter.scatter(_shape, _biomes, flora, flora.all(), cell, [], on)
				if on.has(f):
					checked += 1
				for id: StringName in kept:
					var arr: PackedFloat32Array = kept[id]
					for i in range(0, arr.size(), FloraScatter.STRIDE):
						var local := Vector2(arr[i] - f.centre.x, arr[i + 2] - f.centre.z).rotated(-f.yaw)
						assert_false(f.covers(arr[i], arr[i + 2], FloraScatter.FARM_MARGIN), "no %s on the yard" % id)
						assert_false(f.on_ramp(local), "no %s on the ramp" % id)
						for p in plots:
							assert_false(absf(local.x - p.local.x) <= p.size * 0.5 and absf(local.y - p.local.z) <= p.size * 0.5, "no %s on plot %d" % [id, p.index])
				assert_lte(_count(kept), _count(all))
	assert_gte(checked, _farms.size(), "every farm's cells were checked")


func test_farms_for_a_cell_far_away_is_empty() -> void:
	assert_eq(FloraScatter.farms_for(null, Vector2i.ZERO).size(), 0)
	var f := _farms[0]
	var far := FloraScatter.cell_of(f.centre.x + 3000.0, f.centre.z)
	assert_false(FloraScatter.farms_for(_sites, far).has(f))


func test_layer_draws_near_the_eye_and_solidifies_near_viewers() -> void:
	var f := _farms[0]
	var near := f.centre + Vector3(0.0, 30.0, 0.0)
	var w := FarmLayer.wanted_views(_sites, [], near, 400.0, 1200.0, 0.0)
	assert_eq(w.get(f.id), true, "drawn near the eye")
	w = FarmLayer.wanted_views(_sites, [near], Vector3.INF, 400.0, 1200.0, 0.0)
	assert_eq(w.get(f.id), false, "solid, not drawn, near a viewer")
	w = FarmLayer.wanted_views(_sites, [near + Vector3(5000.0, 0.0, 0.0)], Vector3.INF, 400.0, 1200.0, 0.0)
	assert_false(w.has(f.id), "nothing far away")
	var layer := FarmLayer.new(_sites, _shape, true)
	add_child_autofree(layer)
	layer.update([], near)
	var view := layer.view_of(f.id)
	assert_not_null(view, "made")
	assert_true(view.is_drawn(), "drawn")
	assert_gt(view.body.get_child_count(), 4, "solid")
	assert_eq(view.global_transform, f.transform())
	layer.update([], Vector3(1e6, 0.0, 1e6))
	assert_null(layer.view_of(f.id), "freed far away")
	assert_not_null(layer.ensure(f.id), "ensure makes it")
	layer.update([], Vector3(1e6, 0.0, 1e6))
	assert_not_null(layer.view_of(f.id), "a pinned farm stays")
	var server := FarmLayer.new(_sites, _shape, false)
	add_child_autofree(server)
	server.update([near], near)
	assert_false(server.view_of(f.id).is_drawn(), "a server never draws")


func _count(plants: Dictionary) -> int:
	var n := 0
	for id: StringName in plants:
		n += (plants[id] as PackedFloat32Array).size() / FloraScatter.STRIDE
	return n

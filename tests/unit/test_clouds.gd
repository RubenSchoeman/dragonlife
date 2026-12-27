extends GutTest
## Clouds (docs/design/clouds.md): CloudField, CloudShape, CloudMeshes,
## CloudShadowMap.


func _defs() -> Array:
	return ContentRegistry.all("clouds")


func _def(id: StringName) -> CloudDef:
	return ContentRegistry.get_def("clouds", id) as CloudDef


func _spec(id: StringName, seed_n: int = 3) -> CloudSpec:
	var d := _def(id)
	var s := CloudSpec.new()
	s.def = d
	s.width = (d.width.x + d.width.y) * 0.5
	s.depth = s.width * d.depth_ratio
	s.tall = (d.tall.x + d.tall.y) * 0.5
	s.center = Vector3(100.0, d.base_height.x, -50.0)
	s.yaw = 0.7
	s.shape_seed = seed_n
	CloudShape.fill(s)
	return s


func test_content_has_the_kinds() -> void:
	for id in [&"cumulus", &"cumulus_humilis", &"cumulus_congestus", &"cumulus_fractus", &"cumulonimbus",
			&"stratocumulus", &"altocumulus", &"cirrus"]:
		assert_not_null(_def(id), "cloud kind %s" % id)
	assert_true(_def(&"cumulus").casts_shadow() and _def(&"cumulonimbus").casts_shadow())
	assert_false(_def(&"cirrus").casts_shadow())


func test_same_seed_same_sky() -> void:
	var a := CloudField.new(7, _defs())
	var b := CloudField.new(7, _defs())
	var other := CloudField.new(8, _defs())
	var differs := 0
	for x in range(-6, 6):
		for z in range(-6, 6):
			var sa := a.spec_at(Vector2i(x, z))
			var sb := b.spec_at(Vector2i(x, z))
			assert_eq(sa == null, sb == null)
			if sa != null:
				assert_eq(sa.def.id, sb.def.id)
				assert_eq(sa.center, sb.center)
				assert_eq(sa.shape_seed, sb.shape_seed)
			var so := other.spec_at(Vector2i(x, z))
			if (so == null) != (sa == null) or (so != null and so.center != sa.center):
				differs += 1
	assert_gt(differs, 20, "another seed, another sky")


func test_every_kind_appears_and_some_cells_are_clear() -> void:
	var f := CloudField.new(1, _defs())
	var seen := {}
	var clear := 0
	for x in range(-40, 40):
		for z in range(-40, 40):
			var s := f.spec_at(Vector2i(x, z))
			if s == null:
				clear += 1
			else:
				seen[s.def.id] = int(seen.get(s.def.id, 0)) + 1
	gut.p("kinds over 6400 cells: %s, clear %d" % [seen, clear])
	for d: CloudDef in _defs():
		if d.weight > 0.0:
			assert_true(seen.has(d.id), "%s appears somewhere" % d.id)
		else:
			assert_false(seen.has(d.id), "%s (weight 0: storms only) never appears in the sky" % d.id)
	assert_gt(int(seen[&"cumulus"]), int(seen.get(&"cumulonimbus", 0)), "cumulonimbus is rarer than cumulus")
	assert_between(clear, 6400 / 5, 6400 * 4 / 5, "a mix of clear and cloudy")


func test_cover_zero_is_a_clear_sky() -> void:
	var f := CloudField.new(1, _defs())
	f.cover_scale = 0.0
	for x in range(-5, 5):
		assert_null(f.spec_at(Vector2i(x, 2)))


func test_drift_follows_the_prevailing_wind() -> void:
	var w := WindField.new(4)
	var f := CloudField.new(4, _defs(), w)
	var d := f.drift(100.0)
	assert_almost_eq(d.length(), CloudField.DRIFT_SPEED * 100.0, 0.01)
	assert_almost_eq(angle_difference(d.angle(), w.prevailing()), 0.0, 0.0001)
	assert_eq(f.drift(0.0), Vector2.ZERO)


func test_cells_near_are_within_range() -> void:
	var f := CloudField.new(1, _defs())
	var cells := f.cells_near(500.0, -900.0, 6400.0)
	assert_between(cells.size(), 40, 60)
	for c in cells:
		var mid := (Vector2(c) + Vector2(0.5, 0.5)) * CloudField.CELL_SIZE
		assert_lte(mid.distance_to(Vector2(500.0, -900.0)), 6400.0)


func test_cumulus_is_impressive() -> void:
	for seed_n in [1, 2, 3, 4, 5]:
		var s := _spec(&"cumulus", seed_n)
		assert_gte(s.width, 700.0)
		assert_gt(s.top() - s.center.y, 300.0, "a cumulus towers (%.0f m)" % (s.top() - s.center.y))
		assert_lte(s.top() - s.center.y, s.tall + 1.0, "but not above its own height")
		assert_gt(s.reach(), s.width * 0.35, "and spreads wide")
	var cb := _spec(&"cumulonimbus")
	assert_gt(cb.top() - cb.center.y, 1500.0, "a cumulonimbus towers higher still")


func test_blobs_sit_on_the_base_and_inside_the_box() -> void:
	for d: CloudDef in _defs():
		var s := _spec(d.id)
		assert_between(s.blob_centers.size(), d.blobs.x / 2, d.blobs.y * 2 + 6, "%s blob count" % d.id)
		for i in s.blob_centers.size():
			var c := s.blob_centers[i]
			assert_gte(c.y, 0.0, "%s blob above the base" % d.id)
			assert_lte(c.y + s.blob_radii[i].y, s.tall * 1.05 + 1.0, "%s blob below the top" % d.id)


func test_shape_is_deterministic() -> void:
	var a := _spec(&"cumulus", 9)
	var b := _spec(&"cumulus", 9)
	assert_eq(a.blob_centers, b.blob_centers)
	assert_eq(a.blob_radii, b.blob_radii)
	assert_ne(a.blob_centers, _spec(&"cumulus", 10).blob_centers)


func test_inside_a_blob() -> void:
	var s := _spec(&"cumulus")
	var mid := s.to_drift(s.blob_centers[0])
	assert_gt(s.inside(mid), 0.9, "the middle of a blob is deep inside")
	assert_eq(s.inside(mid + Vector3.UP * 5000.0), 0.0, "far above is outside")


func test_mesh_faces_outward_with_a_flat_base() -> void:
	var s := _spec(&"cumulus")
	var arrays := CloudMeshes.build_arrays(s)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	assert_eq(verts.size(), CloudMeshes.face_count(s) * 3)
	var lowest := INF
	for v in verts:
		lowest = minf(lowest, v.y)
	assert_almost_eq(lowest, 0.0, 0.001, "clipped flat at the base")
	# Godot's front faces are clockwise: the winding normal points inward,
	# the stored normal outward (away from the blob's middle).
	var outward := 0
	var faces := verts.size() / 3
	for f in faces:
		var blob := f / (CloudMeshes.FACES_PER_BLOB)
		var mid := (verts[f * 3] + verts[f * 3 + 1] + verts[f * 3 + 2]) / 3.0
		if normals[f * 3].dot(mid - s.blob_centers[blob]) > 0.0:
			outward += 1
		var wind := (verts[f * 3 + 1] - verts[f * 3]).cross(verts[f * 3 + 2] - verts[f * 3])
		if wind.length() > 0.01:
			assert_lt(wind.dot(normals[f * 3]), 0.0, "clockwise front face")
			if wind.dot(normals[f * 3]) >= 0.0:
				break
	assert_gt(outward, faces * 0.95, "normals face out")


func test_mesh_colours_run_from_base_to_top() -> void:
	var s := _spec(&"cumulus")
	var arrays := CloudMeshes.build_arrays(s)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var low := 0.0
	var high := 0.0
	var nl := 0
	var nh := 0
	for i in verts.size():
		if verts[i].y < 30.0:
			low += colors[i].v
			nl += 1
		elif verts[i].y > s.tall * 0.6:
			high += colors[i].v
			nh += 1
	assert_gt(nl, 0)
	assert_gt(nh, 0)
	assert_gt(high / nh, low / nl + 0.1, "tops brighter than the base")


func test_shadow_map_under_a_cumulus_only() -> void:
	var cu := _spec(&"cumulus")
	var ci := _spec(&"cirrus")
	ci.center = Vector3(3000.0, 2800.0, 3000.0)
	var corner := Vector2(-4096.0, -4096.0)
	var img := CloudShadowMap.paint([cu, ci], corner)
	assert_eq(img.get_width(), CloudShadowMap.RESOLUTION)
	var under := cu.to_drift(cu.blob_centers[0])
	assert_gt(CloudShadowMap.opacity_at(img, corner, under.x, under.z), 0.5, "dark under the cumulus")
	assert_eq(CloudShadowMap.opacity_at(img, corner, 3000.0, 3000.0), 0.0, "cirrus casts none")
	assert_eq(CloudShadowMap.opacity_at(img, corner, -3500.0, 3500.0), 0.0, "clear sky, no shadow")
	var px := floori((under.x - corner.x) / CloudShadowMap.SIZE * CloudShadowMap.RESOLUTION)
	var pz := floori((under.z - corner.y) / CloudShadowMap.SIZE * CloudShadowMap.RESOLUTION)
	var h := img.get_pixel(px, pz).g * CloudShadowMap.HEIGHT_SCALE
	assert_between(h, cu.center.y - 20.0, cu.top(), "the map holds the cloud's height")


func test_content_registry_rejects_a_bad_shape() -> void:
	var d := CloudDef.new()
	d.shape = &"blob"
	assert_false(CloudDef.SHAPES.has(d.shape))


func test_cumulus_come_in_many_forms() -> void:
	var forms := {}
	var ratios := PackedFloat32Array()
	var offsets := PackedFloat32Array()
	for seed_n in range(1, 61):
		var s := _spec(&"cumulus", seed_n)
		forms[s.form] = true
		ratios.append((s.top() - s.center.y) / s.reach())
		# Where the tallest blob stands, as a share of the reach.
		var best := 0
		for i in s.blob_centers.size():
			if s.blob_centers[i].y + s.blob_radii[i].y > s.blob_centers[best].y + s.blob_radii[best].y:
				best = i
		var c := s.blob_centers[best]
		offsets.append(Vector2(c.x, c.z).length() / s.reach())
	gut.p("forms %s" % [forms.keys()])
	assert_eq(forms.size(), CloudShape.HEAP_FORMS.size(), "every form among 60 cumulus")
	var sr := Array(ratios)
	var so := Array(offsets)
	assert_gt(sr.max() / sr.min(), 1.4, "forms alone: some tall and narrow, some low and wide (%.2f..%.2f)" % [sr.min(), sr.max()])
	assert_gt(so.max(), 0.3, "some peaks well off the middle (%.2f)" % so.max())
	assert_lt(so.min(), 0.15, "some peaks in the middle (%.2f)" % so.min())


func test_tops_lean_downwind() -> void:
	var s := _spec(&"cumulus_congestus", 4)
	var down := Vector3(cos(s.wind_angle), 0.0, sin(s.wind_angle))
	var low := 0.0
	var high := 0.0
	var nl := 0
	var nh := 0
	for i in s.blob_centers.size():
		var along := (s.to_drift(s.blob_centers[i]) - s.center).dot(down)
		if s.blob_centers[i].y < s.tall * 0.3:
			low += along
			nl += 1
		elif s.blob_centers[i].y > s.tall * 0.6:
			high += along
			nh += 1
	assert_gt(high / maxi(nh, 1), low / maxi(nl, 1) + 20.0, "the top sits downwind of the base")


func test_shadow_paint_time() -> void:
	var f := CloudField.new(1, _defs())
	var specs: Array = []
	for c in f.cells_near(0.0, 0.0, CloudLayer.RANGE):
		var s := f.spec_at(c)
		if s != null:
			CloudShape.fill(s)
			specs.append(s)
	var t := Time.get_ticks_msec()
	CloudShadowMap.paint(specs, Vector2.ONE * -CloudShadowMap.SIZE * 0.5)
	var ms := Time.get_ticks_msec() - t
	gut.p("shadow map of %d clouds painted in %d ms (worker thread)" % [specs.size(), ms])
	assert_lt(ms, 1000, "painted well within the repaint interval")

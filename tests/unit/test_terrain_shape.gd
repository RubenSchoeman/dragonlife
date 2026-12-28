extends GutTest


func test_same_seed_gives_same_world() -> void:
	var a := TerrainShape.new(42)
	var b := TerrainShape.new(42)
	for i in 50:
		var x := i * 137.0 - 3000.0
		var z := i * -91.0 + 500.0
		assert_eq(a.height_at(x, z), b.height_at(x, z))
		assert_eq(a.sdf_at(x, 10.0, z), b.sdf_at(x, 10.0, z))


func test_different_seed_gives_different_world() -> void:
	var a := TerrainShape.new(1)
	var b := TerrainShape.new(2)
	var different := 0
	for i in 50:
		if absf(a.height_at(i * 200.0, 0.0) - b.height_at(i * 200.0, 0.0)) > 1.0:
			different += 1
	assert_gt(different, 25)


func test_height_range_has_sea_land_and_mountains() -> void:
	var s := TerrainShape.new(1)
	var lowest := INF
	var highest := -INF
	var wet := 0
	var count := 0
	for ix in range(-40, 40):
		for iz in range(-40, 40):
			var h := s.height_at(ix * 250.0, iz * 250.0)
			lowest = minf(lowest, h)
			highest = maxf(highest, h)
			count += 1
			if h < TerrainShape.SEA_LEVEL:
				wet += 1
	gut.p("height range %.1f .. %.1f, water %.0f%%" % [lowest, highest, 100.0 * wet / count])
	assert_lt(lowest, -30.0, "there should be sea")
	assert_gt(highest, 200.0, "there should be mountains")
	assert_lt(highest, 900.0)
	assert_gt(lowest, -200.0)
	assert_between(float(wet) / count, 0.15, 0.6, "water share of the world")


func test_caves_exist_underground_but_not_under_the_sea() -> void:
	var s := TerrainShape.new(1)
	var hollow := 0
	var solid := 0
	var hollow_under_sea := 0
	for ix in range(-30, 30):
		for iz in range(-30, 30):
			var x := ix * 40.0
			var z := iz * 40.0
			var f := s.sample(x, z)
			var h := f[0]
			for d in [15.0, 30.0, 60.0]:
				var v := s.sdf_with_height(x, h - d, z, h, f[4])
				if v > 0.0:
					hollow += 1
					if h < 0.0:
						hollow_under_sea += 1
				else:
					solid += 1
	gut.p("hollow %d of %d underground samples" % [hollow, hollow + solid])
	assert_gt(hollow, 20, "some underground samples should be cave")
	assert_gt(solid, hollow * 3, "most of the underground should be solid")
	assert_eq(hollow_under_sea, 0)


func test_every_kind_of_cave_is_there_at_its_size() -> void:
	var s := TerrainShape.new(1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var found := {TerrainShape.TUNNEL: 0, TerrainShape.NOODLE: 0, TerrainShape.CAVERN: 0}
	var big_rooms := 0
	var wide_tunnels := 0
	for i in 600:
		var x := rng.randf_range(-6000.0, 6000.0)
		var z := rng.randf_range(-6000.0, 6000.0)
		var f := s.sample(x, z)
		if f[0] < 30.0:
			continue
		var y := f[0] - rng.randf_range(35.0, 150.0)
		var parts := s.cave_parts(x, y, z, f[0], f[4])
		if s.sdf_with_height(x, y, z, f[0], f[4]) <= 0.0:
			continue
		for kind: int in found:
			if parts[kind] > 0.0:
				found[kind] += 1
		var p := Vector3(x, y, z)
		if parts[TerrainShape.CAVERN] > 0.0 and _longest(s, p) >= 30.0 and _span(s, p, Vector3.UP) >= 10.0:
			big_rooms += 1
		if parts[TerrainShape.TUNNEL] > 0.0 and parts[TerrainShape.CAVERN] <= 0.0 and _span(s, p, Vector3.UP) >= 6.0:
			wide_tunnels += 1
	gut.p("air samples by kind %s, big rooms %d, tall tunnels %d" % [found, big_rooms, wide_tunnels])
	for kind: int in found:
		assert_gt(found[kind], 0, "cave kind %d should be found" % kind)
	assert_gt(big_rooms, 5, "caverns 30 m+ long and 10 m+ tall")
	assert_gt(wide_tunnels, 3, "tunnels an adult dragon stands up in")


func test_caves_break_the_surface_only_in_cave_mouth_zones() -> void:
	var s := TerrainShape.new(1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var plain := 0
	var mouth_holes := 0
	for i in 4000:
		var x := rng.randf_range(-8000.0, 8000.0)
		var z := rng.randf_range(-8000.0, 8000.0)
		var f := s.sample(x, z)
		if f[0] < 20.0:
			continue
		var hole := false
		for d in [0.5, 1.5, 3.0]:
			if s.sdf_with_height(x, f[0] - d, z, f[0], f[4]) > 0.0:
				hole = true
		# Caverns never come within CHEESE_GUARD_FROM of the surface.
		for d in [1.0, 5.0, 10.0]:
			assert_lt(s.cave_parts(x, f[0] - d, z, f[0], f[4])[TerrainShape.CAVERN], 0.0)
		if f[4] < 0.01:
			plain += 1
			assert_false(hole, "no hole outside a cave-mouth zone at (%.0f, %.0f)" % [x, z])
		elif hole:
			mouth_holes += 1
	assert_gt(plain, 200)
	assert_gt(mouth_holes, 3, "cave mouths open in their zones")


func _span(s: TerrainShape, p: Vector3, dir: Vector3) -> float:
	return _run(s, p, dir) + _run(s, p, -dir)


func _longest(s: TerrainShape, p: Vector3) -> float:
	var best := 0.0
	for i in 8:
		best = maxf(best, _span(s, p, Vector3.RIGHT.rotated(Vector3.UP, PI * i / 8.0)))
	return best


func _run(s: TerrainShape, p: Vector3, dir: Vector3) -> float:
	var t := 0.0
	while t < 120.0 and s.sdf_at(p.x + dir.x * t, p.y + dir.y * t, p.z + dir.z * t) > 0.0:
		t += 1.0
	return t


func test_find_land_returns_dry_low_land() -> void:
	var s := TerrainShape.new(7)
	var p := s.find_land(Vector2.ZERO)
	var h := s.height_at(p.x, p.y)
	assert_between(h, 6.0, 60.0)


func test_water_depth() -> void:
	var s := TerrainShape.new(1)
	for i in 200:
		var x := i * 311.0
		var h := s.height_at(x, 0.0)
		assert_almost_eq(s.water_depth_at(x, 0.0), maxf(-h, 0.0), 0.0001)

extends SceneTree
## Spike: statistics of the cave shapes (sizes, how much air, surface holes).

func _init() -> void:
	var s := TerrainShape.new(1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var counts := {"tunnel": 0, "noodle": 0, "room": 0, "rock": 0}
	var samples := 0
	var holes_mouth := 0
	var holes_plain := 0
	var cols_mouth := 0
	var cols_plain := 0
	var room_pts: Array[Vector3] = []
	var tunnel_pts: Array[Vector3] = []
	var noodle_pts: Array[Vector3] = []
	var t0 := Time.get_ticks_msec()
	var calls := 0
	for i in 3000:
		var x := rng.randf_range(-8000, 8000)
		var z := rng.randf_range(-8000, 8000)
		var f := s.sample(x, z)
		var h := f[0]
		if h < 20.0:
			continue
		var mouth := f[4]
		var hole := false
		for d in [0.5, 1.5, 3.0]:
			if s.sdf_with_height(x, h - d, z, h, mouth) > 0.0:
				hole = true
		if mouth > 0.5:
			cols_mouth += 1
			holes_mouth += int(hole)
		elif mouth < 0.01:
			cols_plain += 1
			holes_plain += int(hole)
		var d := 10.0
		while d < 200.0:
			var y := h - d
			var kind := _kind(s, x, y, z, h, mouth)
			calls += 1
			counts[kind] += 1
			samples += 1
			var p := Vector3(x, y, z)
			if kind == "room" and room_pts.size() < 60 and rng.randf() < 0.1:
				room_pts.append(p)
			if kind == "tunnel" and tunnel_pts.size() < 60 and rng.randf() < 0.2:
				tunnel_pts.append(p)
			if kind == "noodle" and noodle_pts.size() < 60 and rng.randf() < 0.3:
				noodle_pts.append(p)
			d += 4.0
	print("ms per sdf call ~ %.4f" % (float(Time.get_ticks_msec() - t0) / calls))
	for k in counts:
		print("%s %.3f" % [k, float(counts[k]) / samples])
	print("surface holes: mouth %d/%d, plain %d/%d" % [holes_mouth, cols_mouth, holes_plain, cols_plain])
	_sizes(s, "room", room_pts)
	_sizes(s, "tunnel", tunnel_pts)
	_sizes(s, "noodle", noodle_pts)
	quit()


func _kind(s: TerrainShape, x: float, y: float, z: float, h: float, mouth: float) -> String:
	var v := s.sdf_with_height(x, y, z, h, mouth)
	if v <= 0.0:
		return "rock"
	# Which term opened it: test each by turning the others off.
	var keep := [s.cheese, s.noodle_a]
	var depth := h - y
	var room := (s.cheese.get_noise_3d(x, y * TerrainShape.CHEESE_Y_SQUASH, z) - TerrainShape.CHEESE_THRESHOLD) * TerrainShape.CHEESE_SCALE \
		- (1.0 - smoothstep(12.0, 30.0, depth)) * 40.0
	room = minf(room, (TerrainShape.PILLAR_THRESHOLD - s.pillar.get_noise_2d(x, z)) * TerrainShape.PILLAR_SCALE)
	var na := s.noodle_a.get_noise_3d(x, y * 1.4, z)
	var nb := s.noodle_b.get_noise_3d(x, y * 1.4, z)
	var noodle := TerrainShape.NOODLE_RADIUS - sqrt(na * na + nb * nb)
	if room > 0.0:
		return "room"
	if noodle > 0.0 and depth > 8.0:
		return "noodle"
	return "tunnel"


## Horizontal width (shortest of 4 axes through the point, both ways) and height.
func _sizes(s: TerrainShape, name: String, pts: Array[Vector3]) -> void:
	var widths: Array[float] = []
	var heights: Array[float] = []
	var longs: Array[float] = []
	for p in pts:
		var best := INF
		var most := 0.0
		for i in 8:
			var dir := Vector3.RIGHT.rotated(Vector3.UP, PI * i / 8.0)
			var w := _run(s, p, dir) + _run(s, p, -dir)
			best = minf(best, w)
			most = maxf(most, w)
		widths.append(best)
		longs.append(most)
		heights.append(_run(s, p, Vector3.UP) + _run(s, p, Vector3.DOWN))
	widths.sort()
	heights.sort()
	longs.sort()
	var n := widths.size()
	if n == 0:
		print(name, ": none")
		return
	print("%s n=%d width p25 %.0f p50 %.0f p90 %.0f | longest p50 %.0f p90 %.0f | height p50 %.0f p90 %.0f" % [name, n,
		widths[n / 4], widths[n / 2], widths[n * 9 / 10], longs[n / 2], longs[n * 9 / 10], heights[n / 2], heights[n * 9 / 10]])


func _run(s: TerrainShape, p: Vector3, dir: Vector3) -> float:
	var t := 0.0
	while t < 150.0 and s.sdf_at(p.x + dir.x * t, p.y + dir.y * t, p.z + dir.z * t) > 0.0:
		t += 1.0
	return t

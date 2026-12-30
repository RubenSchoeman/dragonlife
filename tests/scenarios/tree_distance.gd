extends Scenario
## The tree distance option: trees are kept and drawn to the chosen distance
## (never past the terrain), and what each distance costs. The free camera
## hangs 120 m over forest and looks along the land; for each distance the
## trees are loaded, then frames are timed. Notes per distance: cells,
## MultiMeshes, trees, load time, average and 99th-percentile frame.
##
## `-- --biome=redwood` measures another biome's trees.
##
## Frame times only mean something with a real renderer
## (`tools/screenshot.sh tree_distance`, screenshots `trees_<m>`); headless it
## checks the counts and ranges only.
const TAGS := ["visual", "world"]

const DISTANCES: Array[int] = [640, 1280, 2048, 3072]
const MEASURE_SECONDS := 5.0
const LOAD_TIMEOUT := 90.0


func timeout_seconds() -> float:
	return 420.0


func run() -> void:
	if not is_headless():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	var w := world()
	var layer := w.flora_layer
	if layer == null:
		check(is_headless(), "a world with a renderer draws plants")
		note("headless", true)
		return
	check(is_equal_approx(layer.tree_distance(), GameOptions.new().tree_range()), "trees start at the default %.0f m" % layer.tree_distance())

	# Terrain as far as it goes (view distance 150 %), so 3072 m trees have land.
	var opts := GameOptions.active().copy()
	opts.view_distance = 1.5
	opts.tree_distance = 3072
	w.use_options(opts)
	var cam := camera()
	var start := dragon_start()
	# The heaviest case: forest with land (not sea) all round, 1 km out.
	var spot := _inland_forest(w, Vector2(start.x, start.z))
	check(spot != Vector2.INF, "forest near the start")
	if spot == Vector2.INF:
		return
	var ground := maxf(w.shape.height_at(spot.x, spot.y), TerrainShape.SEA_LEVEL)
	cam.global_position = Vector3(spot.x, ground + 120.0, spot.y)
	cam.aim_at(cam.global_position + Vector3(0.0, -60.0, -600.0))
	check(await wait_for_area(Vector3(spot.x, ground, spot.y), 64.0, 60.0), "terrain loads round the camera")

	var trees_before := -1
	for metres in DISTANCES:
		var t0 := Time.get_ticks_msec()
		layer.set_tree_distance(metres)
		await wait_frames(3)  # the layer queues the new cells on its next update
		var loaded := false
		while Time.get_ticks_msec() - t0 < LOAD_TIMEOUT * 1000.0:
			await wait_frames(1)
			if layer.is_settled():
				loaded = true
				break
		var load_s := (Time.get_ticks_msec() - t0) / 1000.0
		check(loaded, "%d m: the trees load within %.0f s (%.1f s)" % [metres, LOAD_TIMEOUT, load_s])
		check(is_equal_approx(layer.tree_distance(), metres), "%d m: kept to %.0f m" % [metres, layer.tree_distance()])
		var st := layer.tier_stats(1)
		check(st.plants > trees_before, "%d m: more trees than nearer (%d, before %d)" % [metres, st.plants, trees_before])
		trees_before = st.plants
		var frames := await _frames(MEASURE_SECONDS)
		var key := "trees_%d" % metres
		note(key + "_cells", st.cells)
		note(key + "_multimeshes", st.nodes)
		note(key + "_count", st.plants)
		note(key + "_load_s", snappedf(load_s, 0.1))
		note(key + "_avg_ms", frames[0])
		note(key + "_p99_ms", frames[1])
		note(key + "_fps", snappedf(1000.0 / maxf(frames[0], 0.01), 1.0))
		await screenshot(key)

	layer.set_tree_distance(GameOptions.BASE_TREE_DISTANCE)
	await wait_frames(3)
	check(await _settles(), "back to the default the far cells go again")
	check(is_equal_approx(layer.tree_distance(), GameOptions.BASE_TREE_DISTANCE), "back to %d m" % GameOptions.BASE_TREE_DISTANCE)


func _inland_forest(w: World, from: Vector2) -> Vector2:
	var fallback := Vector2.INF
	for ring in 60:
		for p in TerrainShape._ring_points(ring):
			var pos := from + Vector2(p) * 192.0
			var b := w.biome_at(pos.x, pos.y)
			if b == null or b.id != StringName(str(Cmdline.user_args().get("biome", "forest"))):
				continue
			if fallback == Vector2.INF:
				fallback = pos
			var land := 0
			for k in 16:
				var q := pos + Vector2.from_angle(TAU * k / 16.0) * 1000.0
				if w.shape.height_at(q.x, q.y) > TerrainShape.SEA_LEVEL + 2.0:
					land += 1
			if land >= 15:
				note("spot_land_of_16", land)
				return pos
	return fallback


## Where the player's dragon started.
func dragon_start() -> Vector3:
	return main().dragon.global_position


func _settles() -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < LOAD_TIMEOUT * 1000.0:
		await wait_frames(1)
		if world().flora_layer.is_settled():
			return true
	return false


## [average ms, 99th percentile ms] over `seconds`.
func _frames(seconds: float) -> Array:
	var frames := PackedFloat32Array()
	var elapsed := 0.0
	var last := Time.get_ticks_usec()
	while elapsed < seconds:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1000000.0
		last = now
		elapsed += dt
		frames.append(dt * 1000.0)
	var sorted := frames.duplicate()
	sorted.sort()
	var total := 0.0
	for ms in frames:
		total += ms
	return [snappedf(total / frames.size(), 0.01), snappedf(sorted[int(sorted.size() * 0.99)], 0.01)]

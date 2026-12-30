extends Scenario
## Grass (feature/grass, docs/design/grass.md): forest grows grass round the
## camera, the plains long grass in patches, a desert none; a dragon standing, flapping and flying low and fast
## pushes it; the frame time with grass on and off.
##
## With a real renderer (`tools/screenshot.sh grass`) it draws and measures
## the GrassLayer (screenshots grass_near, grass_far, grass_flap,
## grass_push, grass_plains). Headless (no grass drawn) it builds a GrassMap of its own and
## checks where grass grows.
const TAGS := ["visual", "world"]

const START_STAGE := &"adult"
const MEASURE_SECONDS := 6.0


func timeout_seconds() -> float:
	return 300.0


func run() -> void:
	var d := dragon()
	DebugConsole.execute("time 10")
	DebugConsole.execute("creative on")
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	if is_headless():
		await _headless_map()
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var g := world().grass_layer
	check(g != null, "A client world has a grass layer")
	if g == null:
		return
	check(await _settle(g), "The grass map should settle")
	var spot := _grassy_spot(g, d.global_position)
	check(spot != Vector3.INF, "Grass grows in the forest near the start")
	if spot == Vector3.INF:
		return
	main().teleport_subject(spot + Vector3.UP * 3.0)
	check(await wait_for_landing(30.0), "The dragon lands on the grass")
	check(await _settle(g), "The grass map settles round the grassy spot")
	await wait_seconds(2.0)
	note("density_here", g.map.density_at(d.global_position.x, d.global_position.z))
	check(g.map.density_at(d.global_position.x, d.global_position.z) > 0.0, "Grass where the dragon stands")
	check(g.tile_count() > 20, "Grass tiles are drawn round the dragon (%d)" % g.tile_count())
	note("tiles", g.tile_count())
	note("draws", g.node_count())
	note("blades", g.blade_estimate())
	note("stats", g.stats())
	main().dragon_camera.pitch = -0.25
	await wait_seconds(1.0)
	await screenshot("near")

	# Standing on the grass flattens it a little.
	check(g.pushers().size() >= 1, "The dragon standing on grass pushes it")
	if not g.pushers().is_empty():
		note("stand_strength", snappedf(float(g.pushers()[0]["strength"]), 0.01))

	# Frame cost: the same slowly turning view with grass on and off.
	var on := await _measure(g, true)
	var off := await _measure(g, false)
	g.set_enabled(true)
	note("frame_on", on)
	note("frame_off", off)
	note("grass_cost_ms", snappedf(float(on["avg_ms"]) - float(off["avg_ms"]), 0.01))
	check(float(on["avg_ms"]) < 8.0, "Average frame with grass under the 8 ms budget (%.2f)" % on["avg_ms"])

	# Wing beats: a downdraft pushes the grass outward.
	d.input.flap = true
	var flap_most := 0.0
	var flap_shot := false
	var t := 0.0
	while t < 2.0:
		await wait_frames(1)
		t += get_process_delta_time()
		for p: Dictionary in g.pushers():
			flap_most = maxf(flap_most, float(p["flap"]))
		if not flap_shot and t > 1.0:
			flap_shot = true
			await screenshot("flap")
	note("flap_most", snappedf(flap_most, 0.01))
	check(flap_most > 0.3, "Wing beats near the ground make a downdraft (%.2f)" % flap_most)

	# Flying low and fast bends the grass along the path.
	main().dragon_camera.pitch = -0.35
	d.input.move = Vector2(0.0, 1.0)
	d.input.sprint = true
	var push_most := 0.0
	var shot := false
	var elapsed := 0.0
	while elapsed < 8.0:
		await wait_frames(1)
		elapsed += get_process_delta_time()
		var ground := world().shape.height_at(d.global_position.x, d.global_position.z)
		d.input.flap = d.global_position.y - ground < 2.5
		for p: Dictionary in g.pushers():
			push_most = maxf(push_most, float(p["strength"]))
		if not shot and push_most > 0.6 and elapsed > 2.0:
			shot = true
			await screenshot("push")
	d.input.clear()
	note("push_most", snappedf(push_most, 0.01))
	check(push_most > 0.5, "A low fast pass bends the grass (%.2f)" % push_most)
	if not shot:
		await screenshot("push")

	# From above, far out.
	# Looking back over the grass the dragon came across.
	var here := d.global_position
	var back := Vector3(spot.x - here.x, 0.0, spot.z - here.z)
	back = back.normalized() if back.length() > 1.0 else Vector3.FORWARD
	var cam := camera()
	cam.position = here - back * 20.0 + Vector3.UP * 30.0
	cam.look_at(spot + back * 60.0)
	await wait_seconds(3.0)
	note("far_blades", g.blade_estimate())
	await screenshot("far")

	# Long grass in patches on the plains.
	DebugConsole.execute("findbiome plains")
	await wait_seconds(1.0)
	check(await _settle(g), "The grass map settles on the plains")
	var long_spot := _long_grass_spot(g, cam.position)
	check(long_spot != Vector3.INF, "Long grass grows on the plains")
	if long_spot != Vector3.INF:
		cam.position = long_spot + Vector3(-9.0, 2.5, -9.0)
		cam.look_at(long_spot + Vector3(12.0, 0.5, 12.0))
		await wait_seconds(2.0)
		note("plains_blade_height", g.map.blade_height_at(long_spot.x, long_spot.z))
		note("plains_stats", g.stats())
		await screenshot("plains")
		var turn := func(t: float) -> void: cam.rotation.y = t / MEASURE_SECONDS * TAU
		var p_on := await _measure(g, true, turn)
		var p_off := await _measure(g, false, turn)
		g.set_enabled(true)
		note("plains_frame_on", p_on)
		note("plains_frame_off", p_off)
		note("plains_grass_cost_ms", snappedf(float(p_on["avg_ms"]) - float(p_off["avg_ms"]), 0.01))
		check(float(p_on["avg_ms"]) < 8.0, "Average frame on the plains under the 8 ms budget (%.2f)" % p_on["avg_ms"])

	# No grass in the desert.
	DebugConsole.execute("findbiome desert")
	await wait_seconds(1.0)
	check(await _settle(g), "The grass map settles in the desert")
	var p := cam.position
	note("desert_density", g.map.density_at(p.x, p.z))
	check(g.map.density_at(p.x, p.z) == 0.0, "No grass in the desert")


## Waits until the grass map has worked out every block in reach.
func _settle(g: GrassLayer, timeout: float = 30.0) -> bool:
	var t := 0.0
	while t < timeout:
		await wait_frames(1)
		t += get_process_delta_time()
		if g.is_settled():
			return true
	return false


## The nearest flat spot with full grass within 300 m (a dense texel whose
## neighbours are dense too), or INF.
func _grassy_spot(g: GrassLayer, from: Vector3) -> Vector3:
	for r in range(0, 300, 8):
		for a in 24:
			var q := Vector2(from.x, from.z) + Vector2.from_angle(a * TAU / 24.0) * r
			var ok := true
			for o: Vector2 in [Vector2.ZERO, Vector2(6, 0), Vector2(-6, 0), Vector2(0, 6), Vector2(0, -6)]:
				if g.map.density_at(q.x + o.x, q.y + o.y) < 0.9:
					ok = false
					break
			if ok:
				return Vector3(q.x, g.map.height_at(q.x, q.y), q.y)
	return Vector3.INF


## A spot inside a patch of long grass within 300 m, or INF.
func _long_grass_spot(g: GrassLayer, from: Vector3) -> Vector3:
	for r in range(0, 300, 6):
		for a in 24:
			var q := Vector2(from.x, from.z) + Vector2.from_angle(a * TAU / 24.0) * r
			if g.map.density_at(q.x, q.y) > 0.9 and g.map.blade_height_at(q.x, q.y) > 1.1:
				return Vector3(q.x, g.map.height_at(q.x, q.y), q.y)
	return Vector3.INF


## Frame times over MEASURE_SECONDS with the grass on or off while the
## camera turns slowly round the dragon (or `turn` turns another camera).
func _measure(g: GrassLayer, on: bool, turn: Callable = Callable()) -> Dictionary:
	g.set_enabled(on)
	await wait_seconds(1.0)
	var frames := PackedFloat32Array()
	var elapsed := 0.0
	var last := Time.get_ticks_usec()
	var cam := main().dragon_camera
	var yaw0 := cam.yaw
	var draws := 0
	while elapsed < MEASURE_SECONDS:
		if turn.is_valid():
			turn.call(elapsed)
		else:
			cam.yaw = yaw0 + elapsed / MEASURE_SECONDS * TAU
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1000000.0
		last = now
		elapsed += dt
		frames.append(dt * 1000.0)
		draws = maxi(draws, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	cam.yaw = yaw0
	var sorted := frames.duplicate()
	sorted.sort()
	var total := 0.0
	for f in frames:
		total += f
	return {"avg_ms": snappedf(total / frames.size(), 0.01), "p99_ms": snappedf(sorted[int(sorted.size() * 0.99)], 0.01),
			"frames": frames.size(), "draw_calls": draws}


## Headless: a GrassMap of the scenario's own round the dragon.
func _headless_map() -> void:
	var w := world()
	var map := GrassMap.new(w.shape, w.biomes)
	map.edit_log = w.edits.edit_log
	map.castles = w.castle_sites()
	map.trees = w.ancient_trees()
	map.farms = w.farm_sites()
	map.roads = w.road_net()
	var at := dragon().global_position
	var t := 0.0
	while t < 60.0 and not (map.ready_count() > 0 and map.is_settled()):
		map.update(at)
		await wait_frames(1)
		t += get_process_delta_time()
	note("blocks", map.ready_count())
	check(map.ready_count() == (GrassMap.REACH_BLOCKS * 2 + 1) * (GrassMap.REACH_BLOCKS * 2 + 1),
			"Every block in reach is worked out (%d)" % map.ready_count())
	var grassy := 0
	var wrong := 0
	for i in 400:
		var x := at.x + (i % 20 - 10) * 13.0
		var z := at.z + (i / 20 - 10) * 13.0
		var dens := map.density_at(x, z)
		if dens > 0.0:
			grassy += 1
			# Grass is blended from the WorldMap's 32 m grid (as the ground
			# colour), so one of the four grid points round it must be grassy.
			var tx := floorf(x / GrassMap.TEXEL) * GrassMap.TEXEL + GrassMap.TEXEL * 0.5
			var tz := floorf(z / GrassMap.TEXEL) * GrassMap.TEXEL + GrassMap.TEXEL * 0.5
			var gx := floorf((tx - 16.0) / 32.0)
			var gz := floorf((tz - 16.0) / 32.0)
			var any := false
			for o: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
				if w.biome_at((gx + o.x) * 32.0 + 16.0, (gz + o.y) * 32.0 + 16.0).grass_density > 0.0:
					any = true
			if not any:
				wrong += 1
	note("grassy_points", grassy)
	check(grassy > 20, "Grass grows in the forest round the start (%d of 400 points)" % grassy)
	check(wrong == 0, "No grass away from grassy biomes (%d)" % wrong)
	# Long grass in patches on the plains.
	var spot := w.biomes.find(w.shape, &"plains", Vector2(at.x + 1500.0, at.z - 1500.0))
	map.update(Vector3(spot.x, 0.0, spot.y))
	t = 0.0
	while t < 60.0 and not map.is_settled():
		map.update(Vector3(spot.x, 0.0, spot.y))
		await wait_frames(1)
		t += get_process_delta_time()
	var tall := 0
	var short := 0
	for i in 400:
		var x := spot.x + (i % 20 - 10) * 7.0
		var z := spot.y + (i / 20 - 10) * 7.0
		var bh := map.blade_height_at(x, z)
		if map.density_at(x, z) > 0.0:
			if bh > 1.0:
				tall += 1
			elif bh < 0.6:
				short += 1
	note("plains_tall", tall)
	note("plains_short", short)
	check(tall > 20 and short > 20, "Plains: long grass in patches, short between (%d tall, %d short of 400)" % [tall, short])
	map.shutdown()

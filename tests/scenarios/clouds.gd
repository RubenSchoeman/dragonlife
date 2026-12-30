extends Scenario
## Clouds (feature/clouds, docs/design/clouds.md): kinds placed from the seed
## round the camera, big cumulus, shadows on the ground, a white-out inside
## a cloud, the frame cost with clouds on and off.
##
## With a real renderer (`tools/screenshot.sh clouds`): screenshots
## clouds_ground, clouds_fade, clouds_cumulus, clouds_tower, clouds_shadows (and _off), clouds_inside,
## clouds_dusk. Headless (no clouds drawn) it checks the CloudField itself.
const TAGS := ["visual", "world"]

const MEASURE_SECONDS := 6.0


func timeout_seconds() -> float:
	return 300.0


func run() -> void:
	var w := world()
	DebugConsole.execute("timescale 0")  # the clouds hold still
	DebugConsole.execute("time 11")
	var cam := camera()
	if is_headless():
		check(w.cloud_layer == null, "A headless world draws no clouds")
		var f := CloudField.new(w.world_seed, ContentRegistry.all("clouds"))
		var count := 0
		for c in f.cells_near(cam.position.x, cam.position.z, CloudLayer.RANGE):
			if f.spec_at(c) != null:
				count += 1
		note("clouds_near", count)
		check(count > 5, "Clouds in the sky round the start (%d)" % count)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var cl := w.cloud_layer
	check(cl != null, "A client world has a cloud layer")
	if cl == null:
		return
	var start := cam.position
	var ground := w.shape.height_at(start.x, start.z)
	cam.position = Vector3(start.x, maxf(ground, 0.0) + 30.0, start.z)
	cam.aim_at(cam.position + Vector3(100.0, 22.0, 30.0))
	check(await _settle(cl), "Every cloud in range is built")
	note("stats", cl.stats())
	check(cl.cloud_count() > 5, "Clouds round the camera (%d)" % cl.cloud_count())
	await wait_seconds(2.0)
	await screenshot("ground")

	# Flying on, new clouds are built only where they are still wholly faded
	# into the sky (none pops in).
	cam.position = Vector3(start.x, 300.0, start.z)
	cam.aim_at(cam.position + Vector3(1.0, 0.05, 0.0))
	await wait_seconds(0.5)
	cl.nearest_built = INF
	var flown := 0.0
	var frame_shot := false
	while flown < 6000.0:
		await wait_frames(1)
		var step := 150.0 * get_process_delta_time() * 8.0
		cam.position.x += step
		flown += step
		if not frame_shot and flown > 3000.0:
			frame_shot = true
			await screenshot("fade")
	note("nearest_built", snappedf(cl.nearest_built, 1.0))
	check(cl.nearest_built > CloudLayer.FADE_END, "New clouds are built only past the fade (%.0f m)" % cl.nearest_built)
	cam.position = Vector3(start.x, maxf(ground, 0.0) + 30.0, start.z)
	check(await _settle(cl), "Clouds built again round the start")

	var cu := cl.nearest(cam.position, &"cumulus")
	check(cu != null, "A cumulus within range")
	if cu != null:
		note("cumulus_width", snappedf(cu.width, 1.0))
		note("cumulus_height", snappedf(cu.top() - cu.center.y, 1.0))
		check(cu.top() - cu.center.y > 300.0, "The cumulus towers over 300 m")
		var mid := cl.to_world(cu.center) + Vector3.UP * (cu.top() - cu.center.y) * 0.4
		await _view(cam, mid, cu.width * 1.8, 0.15, "cumulus")

	var cb := cl.nearest(cam.position, &"cumulonimbus")
	if cb == null:
		DebugConsole.execute("clouds cover 3")
		check(await _settle(cl), "Clouds rebuilt at high cover")
		cb = cl.nearest(cam.position, &"cumulonimbus")
	note("cumulonimbus", cb != null)
	if cb != null:
		var mid := cl.to_world(cb.center) + Vector3.UP * (cb.top() - cb.center.y) * 0.35
		await _view(cam, mid, cb.width * 1.5, 0.05, "tower")
	DebugConsole.execute("clouds cover 1")
	check(await _settle(cl), "Clouds back at normal cover")

	# The shadow of a big cloud on the land, with cloud shadows on and off.
	DebugConsole.execute("time 13")
	await wait_seconds(0.5)
	var shaded := 0
	for s: CloudSpec in cl.specs():
		if s.def.casts_shadow():
			shaded += 1
	note("shadow_casters", shaded)
	check(shaded > 0, "Some clouds in range cast a shadow")
	cu = cl.nearest(cam.position, &"cumulus")
	if cu != null:
		var sun := w.sky.to_sun()
		var c := cl.to_world(cu.center)
		var spot := Vector2(c.x, c.z) - Vector2(sun.x, sun.z) / sun.y * (cu.center.y + 150.0 - w_ground(c))
		var foot := Vector3(spot.x, w_ground(Vector3(spot.x, 0.0, spot.y)), spot.y)
		note("shadow_spot", foot)
		note("shadow_info", cl.shadow_info(foot))
		check(float(cl.shadow_info(foot).get("opacity", 0.0)) > 0.3, "The shadow map is dark under the cumulus")
		check(float(cl.shadow_info()["strength"]) > 0.3, "Cloud shadows are strong at 13:00")
		cam.position = foot + Vector3(-1100.0, 260.0, -600.0)
		cam.position.y = maxf(cam.position.y, w_ground(cam.position) + 150.0)
		cam.aim_at(foot)
		await wait_seconds(4.0)
		await screenshot("shadows")
		cl.shadows = false
		await wait_seconds(0.5)
		await screenshot("shadows_off")
		cl.shadows = true

	# Inside a cloud the fog closes in.
	cu = cl.nearest(cam.position, &"cumulus")
	if cu != null:
		cam.position = cl.to_world(cu.to_drift(cu.blob_centers[0]))
		cam.aim_at(cam.position + Vector3(50.0, 0.0, 10.0))
		await wait_seconds(1.0)
		note("in_cloud", snappedf(w.sky.in_cloud, 0.01))
		check(w.sky.in_cloud > 0.5, "The camera is deep inside the cloud (%.2f)" % w.sky.in_cloud)
		check(w.sky.environment.fog_density > SkyRig.FOG_DENSITY * 10.0, "Thick fog inside a cloud")
		await screenshot("inside")
		cam.position += Vector3.UP * 3000.0
		await wait_seconds(0.5)
		check(w.sky.in_cloud < 0.01, "Clear air above the clouds")

	# Frame cost: the same turning view from 250 m with clouds on and off.
	cam.position = Vector3(start.x, maxf(ground, 0.0) + 250.0, start.z)
	var on := await _measure(cam, cl, true)
	var off := await _measure(cam, cl, false)
	cl.set_enabled(true)
	note("frame_on", on)
	note("frame_off", off)
	note("cloud_cost_ms", snappedf(float(on["avg_ms"]) - float(off["avg_ms"]), 0.01))
	check(float(on["avg_ms"]) < 8.0, "Average frame with clouds under the 8 ms budget (%.2f)" % on["avg_ms"])

	DebugConsole.execute("time 18.3")
	cam.position = Vector3(start.x, maxf(ground, 0.0) + 120.0, start.z)
	cam.aim_at(cam.position + Vector3(-100.0, 18.0, -20.0))
	await wait_seconds(2.0)
	await screenshot("dusk")


## Waits until every wanted cloud has its mesh.
func _settle(cl: CloudLayer, timeout: float = 30.0) -> bool:
	var t := 0.0
	await wait_frames(2)
	while t < timeout:
		if cl.wanted_count() > 0 and cl.cloud_count() == cl.wanted_count():
			return true
		await wait_frames(1)
		t += get_process_delta_time()
	return false


## Puts the camera `dist` m from `target` (a bit below), looking at it.
func _view(cam: FreeFlyCamera, target: Vector3, dist: float, rise: float, label: String) -> void:
	var dir := Vector3(1.0, 0.0, 0.4).normalized()
	var at := target - dir * dist
	at.y = maxf(at.y - dist * rise, w_ground(at) + 40.0)
	cam.position = at
	cam.aim_at(target)
	await wait_seconds(3.0)
	await screenshot(label)


func w_ground(p: Vector3) -> float:
	return maxf(world().shape.height_at(p.x, p.z), 0.0)


func _measure(cam: FreeFlyCamera, cl: CloudLayer, on: bool) -> Dictionary:
	cl.set_enabled(on)
	await wait_seconds(1.0)
	var frames := PackedFloat32Array()
	var elapsed := 0.0
	var last := Time.get_ticks_usec()
	var base := cam.position
	while elapsed < MEASURE_SECONDS:
		var a := elapsed / MEASURE_SECONDS * TAU
		cam.position = base
		cam.aim_at(base + Vector3(cos(a), 0.12, sin(a)))
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1000000.0
		last = now
		elapsed += dt
		frames.append(dt * 1000.0)
	var sorted := frames.duplicate()
	sorted.sort()
	var total := 0.0
	for f in frames:
		total += f
	return {"avg_ms": snappedf(total / frames.size(), 0.01), "p99_ms": snappedf(sorted[int(sorted.size() * 0.99)], 0.01),
			"frames": frames.size()}

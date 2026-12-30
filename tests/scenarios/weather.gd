extends Scenario
## Weather (feature/clouds, docs/design/clouds.md, "Weather"): the console
## sets it and hands it back; the clouds follow it; overcast closes a grey
## deck over the sky, rain falls round the camera (not above the deck, not
## in a cave), the ground gets wet; frame cost with rain on and off.
##
## With a real renderer (`tools/screenshot.sh weather`): screenshots
## weather_cloudy, weather_congestus, weather_overcast, weather_rain,
## weather_rain_up, weather_above, weather_dusk_rain.
const TAGS := ["visual", "world"]

const MEASURE_SECONDS := 5.0


func timeout_seconds() -> float:
	return 300.0


func run() -> void:
	var w := world()
	DebugConsole.execute("timescale 0")
	DebugConsole.execute("time 11")
	var cam := camera()
	var now := w.clock.seconds

	# Console: set, show, hand back.
	check(DebugConsole.execute("weather rain now").begins_with("Weather rain"), "`weather rain now` sets rain")
	check(w.weather.current_id(now) == &"rain", "The weather is rain")
	check(w.weather.mix_at(now).rain > 0.99, "Rain at once")
	check(DebugConsole.execute("weather").contains("set from the console"), "`weather` says it was set")
	check(DebugConsole.execute("weather snowstorm").begins_with("Unknown"), "An unknown kind is refused")
	DebugConsole.execute("weather auto")
	check(not w.weather.is_overridden(now + 1.0), "`weather auto` hands it back")
	DebugConsole.execute("weather fair now")
	if is_headless():
		check(w.weather_layer == null, "A headless world draws no weather")
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var wl := w.weather_layer
	var cl := w.cloud_layer
	var start := cam.position
	var ground := maxf(w.shape.height_at(start.x, start.z), 0.0)
	cam.position = Vector3(start.x, ground + 30.0, start.z)
	cam.aim_at(cam.position + Vector3(100.0, 25.0, 30.0))
	await _settle(cl)
	await wait_seconds(1.5)

	# Cloudy: more and bigger heaps; cumulus congestus among them.
	DebugConsole.execute("weather cloudy now")
	await wait_seconds(1.5)
	await _settle(cl)
	await wait_seconds(CloudLayer.GROW_SECONDS + 2.0)
	note("cloudy_stats", cl.stats())
	await screenshot("cloudy")
	var cg := cl.nearest(cam.position, &"cumulus_congestus")
	note("congestus", cg != null)
	if cg != null:
		var mid := cl.to_world(cg.center) + Vector3.UP * (cg.top() - cg.center.y) * 0.4
		var dir := Vector3(1.0, 0.0, 0.4).normalized()
		cam.position = mid - dir * cg.width * 1.8
		cam.position.y = maxf(cam.position.y - 200.0, maxf(w.shape.height_at(cam.position.x, cam.position.z), 0.0) + 40.0)
		cam.aim_at(mid)
		await wait_seconds(2.0)
		await screenshot("congestus")

	# Overcast: the deck closes, the sun dims, the sky greys.
	cam.position = Vector3(start.x, ground + 30.0, start.z)
	cam.aim_at(cam.position + Vector3(100.0, 30.0, 30.0))
	DebugConsole.execute("weather overcast now")
	await wait_seconds(1.5)
	check(wl.deck_visible(), "The overcast deck is drawn")
	check(w.sky.weather_grey > 0.5, "The sky turns grey under overcast (%.2f)" % w.sky.weather_grey)
	check(w.sky.light.light_energy < SkyRig.SUN_ENERGY * 0.6, "The sun is dim under overcast")
	check(not wl.rain_visible(), "No rain from overcast alone")
	await wait_seconds(1.0)
	await screenshot("overcast")

	# Rain.
	DebugConsole.execute("weather rain now")
	await wait_seconds(4.0)
	note("rain_stats", wl.stats())
	check(wl.rain_visible() and wl.rain_level > 0.9, "Rain falls round the camera (%.2f)" % wl.rain_level)
	cam.aim_at(cam.position + Vector3(100.0, -5.0, 30.0))
	await wait_seconds(1.0)
	await screenshot("rain")
	cam.aim_at(cam.position + Vector3(40.0, 60.0, 10.0))
	await wait_seconds(0.5)
	await screenshot("rain_up")
	check(wl.wet > 0.0, "The ground starts to get wet (%.2f)" % wl.wet)

	# Frame cost of the rain.
	var on := await _measure(cam)
	DebugConsole.execute("weather fair now")
	await wait_seconds(4.0)
	var off := await _measure(cam)
	DebugConsole.execute("weather rain now")
	note("frame_rain", on)
	note("frame_fair", off)
	note("rain_cost_ms", snappedf(float(on["avg_ms"]) - float(off["avg_ms"]), 0.01))
	check(float(on["avg_ms"]) < 8.0, "Average frame in rain under the 8 ms budget (%.2f)" % on["avg_ms"])

	# Inside the deck: white-out. Above it: sun, no rain.
	cam.position = Vector3(start.x, WeatherLayer.DECK_BASE, start.z)
	await wait_seconds(1.0)
	check(w.sky.in_deck > 0.5, "Inside the deck (%.2f)" % w.sky.in_deck)
	cam.position = Vector3(start.x, WeatherLayer.DECK_BASE + 600.0, start.z)
	cam.aim_at(cam.position + Vector3(400.0, -120.0, 100.0))
	await wait_seconds(4.0)
	check(wl.rain_level < 0.05, "No rain above the deck (%.2f)" % wl.rain_level)
	check(w.sky.light.light_energy > SkyRig.SUN_ENERGY * 0.8, "Sunshine above the deck")
	await screenshot("above")

	# In a cave (under the ground): no rain drawn.
	cam.position = Vector3(start.x, w.shape.height_at(start.x, start.z) - 12.0, start.z)
	await wait_seconds(4.0)
	check(wl.rain_level < 0.05, "No rain under the ground (%.2f)" % wl.rain_level)

	DebugConsole.execute("time 18.4")
	cam.position = Vector3(start.x, ground + 30.0, start.z)
	cam.aim_at(cam.position + Vector3(-100.0, 10.0, -20.0))
	await wait_seconds(4.0)
	await screenshot("dusk_rain")
	DebugConsole.execute("weather auto")


func _settle(cl: CloudLayer, timeout: float = 30.0) -> bool:
	var t := 0.0
	await wait_frames(2)
	while t < timeout:
		if cl.wanted_count() > 0 and cl.cloud_count() == cl.wanted_count():
			return true
		await wait_frames(1)
		t += get_process_delta_time()
	return false


func _measure(cam: FreeFlyCamera) -> Dictionary:
	await wait_seconds(0.5)
	var frames := PackedFloat32Array()
	var elapsed := 0.0
	var last := Time.get_ticks_usec()
	var base := cam.position
	while elapsed < MEASURE_SECONDS:
		var a := elapsed / MEASURE_SECONDS * TAU
		cam.position = base
		cam.aim_at(base + Vector3(cos(a), 0.1, sin(a)))
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1000000.0
		last = now
		elapsed += dt
		frames.append(dt * 1000.0)
	var total := 0.0
	for f in frames:
		total += f
	var sorted := frames.duplicate()
	sorted.sort()
	return {"avg_ms": snappedf(total / frames.size(), 0.01), "p99_ms": snappedf(sorted[int(sorted.size() * 0.99)], 0.01)}

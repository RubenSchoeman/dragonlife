extends Scenario
## Storms (feature/storms, docs/design/storms.md): the console starts one
## far off heading near you, and on top of you; inside it the wind shoves a
## hovering dragon downwind (none with the ratio at 0) and bounces it; a
## bolt passes through a flying dragon and kills it standing; save and read
## back keep the storm; `storm stop` lets it die away.
##
## With a real renderer (`tools/screenshot.sh storm`): the storm's clouds
## are built, rain and darkness inside, a bolt drawn with thunder on its way;
## the frame cost with the storm on and off; screenshots storm_wall,
## storm_inside, storm_bolt, storm_above.
const TAGS := ["visual", "world"]

const SAVE := "scenario_storm"
const MEASURE_SECONDS := 4.0


func timeout_seconds() -> float:
	return 300.0


func run() -> void:
	var session := main().session
	var w := world()
	var s := w.storm
	var d := dragon()
	DebugConsole.execute("time 13")
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	var home := d.global_position
	var flat := Vector2(home.x, home.z)

	# Console: a storm far off, heading near.
	check(DebugConsole.execute("storm").begins_with("No storm"), "`storm` says there is none")
	check(DebugConsole.execute("storm start").begins_with("Storm started"), "`storm start` starts one")
	var now := w.clock.seconds
	check(s.is_on(now), "A storm is on")
	check(absf(s.centre_at(now).distance_to(flat) - s.def.spawn_distance) < 1.0, "It starts the spawn distance away")
	check(s.strength_at(flat, now + s.grow) == 0.0, "Not on the player yet")
	check(DebugConsole.execute("storm").contains("km away"), "`storm` describes it")
	check(DebugConsole.execute("storm here nosuchstorm").begins_with("Unknown"), "An unknown kind is refused")

	if not is_headless():
		await _draw_far(w)
		d = dragon()
		check(await wait_for_area(home, 8.0), "The ground loads round the dragon again")

	# On top of us, grown in at once.
	DebugConsole.execute("storm here")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	s.begin_at(s.def, flat, w.clock.seconds, rng, 0.5)
	await wait_seconds(1.0)
	now = w.clock.seconds
	check(s.strength_at(flat, now) > 0.95, "Full strength in the middle (%.2f)" % s.strength_at(flat, now))
	note("storm", s.describe(flat, now))

	# Save and read back: the storm survives.
	_delete_save()
	session.world_save = WorldSave.named(SAVE)
	session.world_save.world_seed = w.world_seed
	check(session.save_world().begins_with("Saved"), "The world saves")
	var r := WorldSave.read(session.world_save.dir)
	check(r.has("save"), "The save reads back")
	if r.has("save"):
		var back := StormState.new()
		back.from_dict((r["save"] as WorldSave).storm)
		check(back.def == s.def and back.storm_seed == s.storm_seed and back.centre_at(now + 50.0).distance_to(s.centre_at(now + 50.0)) < 0.01,
				"The read-back storm is the same storm")
	session.world_save = null
	_delete_save()

	# The wind: hover up there and drift downwind; with the ratio at 0, no drift.
	session.teleport_local(Vector3(home.x, w.shape.height_at(home.x, home.z) + 160.0, home.z))
	d.input.clear()
	d.input.flap = true
	var ready_by := Time.get_ticks_msec() + 15000
	while not (d.is_terrain_ready() and d.motion.mode == DragonMode.AIR) and Time.get_ticks_msec() < ready_by:
		await get_tree().physics_frame
	await wait_physics_frames(30)
	var gusts := []
	var from := d.global_position
	for i in 180:
		await get_tree().physics_frame
		if i % 20 == 0:
			gusts.append(snappedf(d.storm_gust.length(), 0.1))
	var moved := d.global_position - from
	var downwind := Vector2(moved.x, moved.z).dot(s.direction())
	note("gusts", gusts)
	note("drift_3s", downwind)
	check(d.motion.mode == DragonMode.AIR, "The dragon hovers in the storm")
	check(d.storm_gust != Vector3.ZERO, "The storm's wind acts on it")
	check(downwind > 10.0, "Hovering 3 s it is blown downwind (%.1f m)" % downwind)
	check(DebugConsole.execute("storm wind").begins_with("Storm wind here"), "`storm wind` reports it")
	DebugConsole.execute("setting storm_wind 0")
	await wait_physics_frames(10)
	from = d.global_position
	await wait_physics_frames(120)
	moved = d.global_position - from
	check(Vector2(moved.x, moved.z).length() < 3.0, "With storm_wind 0 it hovers in place (%.1f m)" % Vector2(moved.x, moved.z).length())
	DebugConsole.execute("setting storm_wind 1")

	# A bolt passes through it in the air.
	var below := Vector3(d.global_position.x, session.storms.ground_y(Vector2(d.global_position.x, d.global_position.z)), d.global_position.z)
	var hit := session.storms.strike(below)
	check(not d.vitals.dead and int(hit["dragons"]) == 0, "A bolt passes through a flying dragon")
	var air_hit := session.storms.strike(d.global_position)
	check(not d.vitals.dead and int(air_hit["dragons"]) == 0, "Even straight through it in the air")
	if not is_headless():
		await _draw_inside(w, session)

	# Standing on the ground it is killed.
	d = dragon()
	d.input.clear()
	session.teleport_local(home + Vector3.UP * 2.0)
	check(await wait_for_landing(30.0), "The dragon lands")
	var kills := int(session.storms.stats["kills"])
	var out := DebugConsole.execute("storm strike here")
	note("strike", out)
	check(d.vitals.dead, "A bolt kills a dragon on the ground")
	check(int(session.storms.stats["kills"]) > kills, "The kill is counted")

	# Strikes come on their own.
	var strikes := int(session.storms.stats["strikes"])
	var waited := 0.0
	# 24 a minute: one in 15 s all but surely (e^-6).
	while int(session.storms.stats["strikes"]) == strikes and waited < 15.0:
		await wait_seconds(0.5)
		waited += 0.5
	note("first_strike_s", waited)
	check(int(session.storms.stats["strikes"]) > strikes, "Lightning strikes on its own in the storm")

	# Stop: it dies away.
	check(DebugConsole.execute("storm stop").begins_with("The storm dies away"), "`storm stop` lets it die away")
	check(s.end_time() <= w.clock.seconds + s.def.fade_seconds + 0.1, "It ends within the fade")
	if not is_headless():
		await _fade_out(w)


## The clouds fade into the sky as it dies away (owner play-test: shrinking
## clouds looked as if they ran off every way); none shrinks.
func _fade_out(w: World) -> void:
	var cl := w.cloud_layer
	var cam := camera()
	cam.aim_at(cam.position + Vector3(400.0, 120.0, 100.0))
	await wait_seconds(1.0)
	var before := cl.storm_presence()
	DebugConsole.execute("timescale 10")
	await wait_seconds(s_fade(w) * 0.5 / 10.0)
	var mid := cl.storm_presence()
	note("presence_before_mid", [snappedf(before, 0.01), snappedf(mid, 0.01)])
	check(mid < before - 0.2 and mid > 0.05, "Half way the clouds are half faded (%.2f → %.2f)" % [before, mid])
	var scales := cl.storm_node_scales()
	check(not scales.is_empty() and scales.min() == 1.0 and scales.max() == 1.0, "No storm cloud shrinks (%d drawn)" % scales.size())
	await screenshot("fading")
	await wait_seconds(s_fade(w) * 0.6 / 10.0 + 1.0)
	DebugConsole.execute("timescale 1")
	check(not w.storm.is_on(w.clock.seconds) and cl.storm_drawn() == 0, "Gone when it is over")


func s_fade(w: World) -> float:
	return w.storm.def.fade_seconds if w.storm.def != null else 120.0


## Far: the storm's wall of cloud is built as it comes into range.
func _draw_far(w: World) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var cl := w.cloud_layer
	var cam := camera()
	var s := w.storm
	var now := w.clock.seconds
	var mid := s.centre_at(now)
	# 7 km from its middle: its front clouds (within 2.2 km of the middle)
	# are coming into view.
	var at := mid + (Vector2(cam.position.x, cam.position.z) - mid).normalized() * 7000.0
	cam.position = Vector3(at.x, maxf(w.shape.height_at(at.x, at.y), 0.0) + 120.0, at.y)
	cam.aim_at(Vector3(mid.x, 900.0, mid.y))
	await wait_frames(3)
	var deadline := Time.get_ticks_msec() + 30000
	while cl.storm_waiting() > 0 and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	note("storm_far_stats", cl.stats())
	check(cl.storm_known() > 40, "The storm's clouds are made (%d)" % cl.storm_known())
	check(cl.storm_drawn() > 0, "The nearest are drawn while it is still far (%d)" % cl.storm_drawn())
	await wait_seconds(1.0)
	await screenshot("wall")


## Inside: rain, dark, a bolt and its thunder, the frame cost.
func _draw_inside(w: World, session: Session) -> void:
	var cam := camera()
	var d := main().dragon
	var cl := w.cloud_layer
	var wl := w.weather_layer
	cam.position = d.global_position + Vector3(0.0, -100.0, 30.0)
	cam.position.y = maxf(w.shape.height_at(cam.position.x, cam.position.z), 0.0) + 25.0
	cam.aim_at(cam.position + Vector3(200.0, 60.0, 50.0))
	await wait_seconds(4.0)
	note("inside_weather", wl.stats())
	check(wl.storm_level > 0.9, "The weather layer is in the storm (%.2f)" % wl.storm_level)
	check(wl.rain_visible(), "It rains in the storm")
	check(w.sky.weather_grey > 0.8, "The sky is grey (%.2f)" % w.sky.weather_grey)
	check(w.sky.light.light_energy < SkyRig.SUN_ENERGY * 0.3, "It is dark")
	await screenshot("inside")
	var v := session.storms.view()
	var thunder := v.thunders
	var bolt_at := cam.position + Vector3(260.0, 0.0, 70.0)
	bolt_at.y = session.storms.ground_y(Vector2(bolt_at.x, bolt_at.z))
	var struck := session.storms.strike(bolt_at)
	note("bolt_fire", struck["fire"])
	check(v.bolts_showing() > 0, "The bolt is drawn")
	check(w.sky.flash > 0.5, "The sky flashes")
	var t0 := Time.get_ticks_usec()
	await get_tree().process_frame
	note("strike_frame_ms", (Time.get_ticks_usec() - t0) / 1000.0)
	note("bolt_from_camera_m", cam.global_position.distance_to(bolt_at))
	var shown := []
	for c: Node in v.get_children():
		var m := c as MeshInstance3D
		if m != null:
			shown.append([m.is_visible_in_tree(), str(m.get_aabb()), m.mesh.get_faces().size()])
	note("bolt_nodes", shown)
	note("bolt_on_screen", str(cam.unproject_position(bolt_at + Vector3.UP * 100.0)) + (" behind" if cam.is_position_behind(bolt_at) else ""))
	note("view_cam", str(get_viewport().get_camera_3d().global_position) + " / " + str(cam.global_position))
	await screenshot("bolt")
	var frames := []
	for i in 8:
		var f0 := Time.get_ticks_usec()
		await get_tree().process_frame
		frames.append(snappedf((Time.get_ticks_usec() - f0) / 1000.0, 0.1))
	note("frames_after_strike_ms", frames)
	await wait_seconds(v.last_thunder_delay + 0.5)
	check(v.thunders > thunder, "Thunder is heard after %.1f s" % v.last_thunder_delay)

	# Frame cost: the storm drawn, then not.
	var on := await _frame_ms(MEASURE_SECONDS)
	cl.storm = null
	await wait_frames(5)
	var off := await _frame_ms(MEASURE_SECONDS)
	cl.storm = w.storm
	note("frame_ms_storm_on", on)
	note("frame_ms_storm_off", off)
	note("storm_cost_ms", on - off)
	note("storm_faces", cl.face_count())
	await wait_frames(5)

	# From above the towers.
	cam.position.y = 3400.0
	cam.aim_at(cam.position + Vector3(1500.0, -900.0, 400.0))
	await wait_seconds(2.0)
	await screenshot("above")


func _frame_ms(seconds: float) -> float:
	var total := 0.0
	var n := 0
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
		total += get_process_delta_time() * 1000.0
		n += 1
	return total / maxf(n, 1)


func _delete_save() -> void:
	var dir := WorldSave.named(SAVE).dir
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)

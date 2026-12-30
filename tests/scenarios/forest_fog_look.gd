extends Scenario
## What the forest fog looks like and costs (docs/design/forest_fog.md). Full
## world on purpose: it needs real woods, their trees and the land between.
## Real rain is set and stopped, night comes, the fog rises by itself; then
## pictures from inside the woods, with and without it, and frame times for
## the same views with the fog on and off. `-- --biome=swamp` looks at other
## woods. With a renderer only (`tools/screenshot.sh forest_fog_look`).
const TAGS := ["visual", "world"]

const MEASURE_SECONDS := 4.0


func timeout_seconds() -> float:
	return 300.0


func run() -> void:
	var w := world()
	if is_headless():
		check(w.forest_fog == null, "A headless world draws no fog")
		return
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	DisplayServer.window_set_size(Vector2i(1920, 1080))  # the cost goes with the pixels
	DebugConsole.execute("timescale 0")
	var fog := w.forest_fog
	var spot := _woods(w)
	check(spot != Vector2.INF, "Woods near the start")
	if spot == Vector2.INF:
		return
	var ground := w.shape.height_at(spot.x, spot.y)
	var cam := camera()
	cam.global_position = Vector3(spot.x, ground + 5.0, spot.y)
	check(await wait_for_area(Vector3(spot.x, ground, spot.y), 48.0, 90.0), "Terrain loads")
	var t0 := Time.get_ticks_msec()
	while not w.flora_layer.is_settled() and Time.get_ticks_msec() - t0 < 60000:
		await wait_frames(1)

	# Rain in the evening that stops at 20:00, and the night after it.
	DebugConsole.execute("time 17")
	DebugConsole.execute("weather rain 3 now")
	DebugConsole.execute("time 19.5")
	await wait_seconds(2.0)
	check(fog.level < 0.05, "No fog while it rains (%s)" % fog.stats())
	DebugConsole.execute("time 23")
	await wait_seconds(1.0 / ForestFog.GLIDE + 1.0)
	note("stats", fog.stats())
	check(fog.level > 0.9, "Fog after the rain at night (%s)" % fog.stats())
	DebugConsole.execute("weather fair now")
	await wait_seconds(3.0)

	var eye := Vector3(spot.x, ground, spot.y)
	for view: Array in [
			["inside", Vector3(0.0, 4.0, 0.0), Vector3(40.0, 5.0, 25.0)],
			["treetops", Vector3(0.0, 24.0, 0.0), Vector3(80.0, 8.0, 50.0)],
			["above", Vector3(0.0, 90.0, 0.0), Vector3(300.0, -20.0, 180.0)]]:
		var at: Vector3 = eye + view[1]
		at.y = maxf(at.y, w.shape.height_at(at.x, at.z) + (view[1] as Vector3).y)
		cam.global_position = at
		cam.aim_at(eye + view[2])
		DebugConsole.execute("fog 0")
		await wait_seconds(1.0)
		await screenshot("%s_without" % view[0])
		var off := await _frame_ms()
		DebugConsole.execute("fog 1")
		await wait_seconds(0.5)
		await screenshot("%s_fog" % view[0])
		var on := await _frame_ms()
		note("gpu_ms_%s" % view[0], {"without": off, "fog": on, "cost": snappedf(on - off, 0.01)})
		check(on - off < 2.0, "%s: the fog costs under 2 ms a frame (%.2f)" % [view[0], on - off])

	# The dearest case: many gaps open at once, seen from inside.
	cam.global_position = eye + Vector3(0.0, 4.0, 0.0)
	cam.aim_at(eye + Vector3(40.0, 5.0, 25.0))
	await wait_seconds(0.5)
	for i in ForestFog.MAX_GUSTS:
		fog.gust(eye + Vector3(i * 4.0, 3.0, 0.0), GustRules.axis(i * 0.8, false), 9.0)
	note("gpu_ms_inside_8_gusts", await _frame_ms())

	# As one plays it: the dragon in the fog, and a gust.
	var d := dragon()
	var clear := _clearing(w, spot)
	DebugConsole.execute("tp %f %f" % [clear.x, clear.y])
	check(await wait_for_landing(60.0), "The dragon lands in the woods")
	await wait_seconds(2.0)
	await screenshot("dragon")
	d.input.gust = true
	await wait_physics_frames(3)
	d.input.gust = false
	await wait_seconds(AttackPose.GUST_CONTACT + FogRules.GUST_OPEN + 0.4)
	await screenshot("gust")
	DebugConsole.execute("nightvision on")
	await wait_seconds(FogRules.gust_seconds())
	await screenshot("nightvision")
	DebugConsole.execute("nightvision off")
	DebugConsole.execute("fog auto")
	DebugConsole.execute("time 9")
	await wait_seconds(1.0 / ForestFog.GLIDE + 1.0)
	check(not fog.visible, "By day it is gone (%s)" % fog.stats())


## The nearest place (x, z) with woods for 100 m round it.
func _woods(w: World) -> Vector2:
	var want := StringName(str(Cmdline.user_args().get("biome", "redwood")))
	var start: Vector3 = main().dragon.global_position
	for ring in 80:
		for p in TerrainShape._ring_points(ring):
			var pos := Vector2(start.x, start.z) + Vector2(p) * 96.0
			var all := true
			for k in 9:
				var q := pos + (Vector2.from_angle(TAU * k / 8.0) * 100.0 if k < 8 else Vector2.ZERO)
				var b := w.biome_at(q.x, q.y)
				all = all and b != null and b.id == want
			if all:
				return pos
	return Vector2.INF


## The spot within 50 m of `near` furthest from any trunk, so no tree stands
## between the dragon and the camera behind it.
func _clearing(w: World, near: Vector2) -> Vector2:
	var trunks := PackedVector2Array()
	for x in range(-2, 3):
		for z in range(-2, 3):
			var plants := w.flora_in_cell_at(near.x + x * FloraScatter.CELL, near.y + z * FloraScatter.CELL)
			for id: StringName in plants:
				if not w.flora.get_by_id(id).climbable:
					continue
				var a: PackedFloat32Array = plants[id]
				for i in range(0, a.size(), FloraScatter.STRIDE):
					trunks.append(Vector2(a[i], a[i + 2]))
	var best := near
	var best_gap := 0.0
	for x in range(-50, 51, 5):
		for z in range(-50, 51, 5):
			var p := near + Vector2(x, z)
			var gap := INF
			for t in trunks:
				gap = minf(gap, p.distance_to(t))
			if gap > best_gap:
				best_gap = gap
				best = p
	note("clearing_m", snappedf(best_gap, 0.1))
	return best


## Average time (ms) the graphics card spends on a frame, over
## MEASURE_SECONDS. Not the frame time: that waits for the processor here,
## so it would hide the cost.
func _frame_ms() -> float:
	var n := 0
	var sum := 0.0
	var view := get_viewport().get_viewport_rid()
	var from := Time.get_ticks_usec()
	while Time.get_ticks_usec() - from < MEASURE_SECONDS * 1000000.0:
		await get_tree().process_frame
		sum += RenderingServer.viewport_get_measured_render_time_gpu(view)
		n += 1
	return snappedf(sum / maxi(n, 1), 0.01)

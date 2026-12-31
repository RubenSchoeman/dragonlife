extends Scenario
## The heaviest situations at the highest video options, measured one after
## another (docs/PERFORMANCE.md; run with tools/perf_heavy.sh, never part of
## tools/check.sh). Notes per situation what FrameProbe.summary() gives, the
## load per part of the game (PerfStats) and the counts that explain them.
##
## Needs the full world: forests, castles, farms and weather over real land.
##   --only=<name,...>   these situations only (default all, in SITUATIONS' order)
##   --off=<thing,...>   without: shadows clouds grass trees water msaa roads fauna hud
##   --trees=<m> --leaves=<m> --view=<ratio> --quality=<level>   other video options
##   --seconds=<n>       measured per situation
##   --vsync             as played: vsync on
##   --shots             a picture of each

const SITUATIONS: Array[String] = ["still", "flight", "flight_fast", "woods", "fog", "rain", "storm", "castle", "crowd", "wildfire"]
const LOAD_LIMIT := 150.0
## Where the flight route starts and its direction (seed 235925812: woods).
const ROUTE := Vector2(-300.0, 300.0)
const ROUTE_DIR := Vector3(0.8, 0.0, 0.6)

var probe := FrameProbe.new()
var _args := {}
var _off := PackedStringArray()
## Called every frame, also while things load (keeps a dragon flying).
var _each_frame := Callable()


func timeout_seconds() -> float:
	return 2400.0


func wants_fauna() -> bool:
	return true


func wants_farms() -> bool:
	return true


func wants_wild() -> bool:
	return true


func run() -> void:
	_args = Cmdline.user_args()
	_off = str(_args.get("off", "")).split(",", false)
	if is_headless():
		check(false, "This measures drawing: it needs a renderer (tools/perf_heavy.sh)")
		return
	add_child(probe)
	probe.terrain = world().terrain
	note("voxel_terrain_stats", world().terrain.get_statistics())
	note("voxel_engine_stats", VoxelEngine.get_stats())
	_use_options()
	DebugConsole.execute("creative on")
	DebugConsole.execute("weather clear now")
	check(await wait_for_landing(), "The dragon lands after spawning")
	var only := str(_args.get("only", ",".join(SITUATIONS))).split(",", false)
	for name in only:
		if not SITUATIONS.has(name):
			check(false, "Unknown situation %s (%s)" % [name, ", ".join(SITUATIONS)])
			continue
		_calm()
		await call("_" + name)
	check(true, "measured")


func _process(delta: float) -> void:
	if _each_frame.is_valid():
		_each_frame.call(delta)


func _use_options() -> void:
	var o := GameOptions.active().copy()
	o.window_mode = "fullscreen"
	o.view_distance = str(_args.get("view", "1.5")).to_float()
	o.tree_distance = int(_args.get("trees", "3072"))
	o.leaf_distance = int(_args.get("leaves", "3072"))
	o.quality = str(_args.get("quality", "high"))
	o.vsync = _args.has("vsync")
	get_tree().root.msaa_3d = Viewport.MSAA_DISABLED if _off.has("msaa") else o.msaa()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if o.vsync else DisplayServer.VSYNC_DISABLED)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	Engine.max_fps = 0
	GameOptions.set_active(o)
	var w := world()
	w.use_options(o)
	if _off.has("shadows"):
		w.sky.light.shadow_enabled = false
		w.cloud_layer.shadows = false
	if _off.has("clouds"):
		w.cloud_layer.set_enabled(false)
	if _off.has("grass"):
		w.grass_layer.set_enabled(false)
	if _off.has("trees"):
		w.flora_layer.queue_free()
		w.flora_layer = null
	if _off.has("water"):
		w.water.visible = false
	if _off.has("roads"):
		w.road_layer.queue_free()
	if _off.has("collision"):
		w.terrain.generate_collisions = false
	if _off.has("fauna"):
		main().session.fauna.spawning = false
		main().session.wild.enabled = false
	if _off.has("hud"):
		main().hud.visible = false
	note("options", {"view": o.view_distance, "trees": o.tree_distance, "leaves": o.leaf_distance, "quality": o.quality, "vsync": o.vsync,
			"off": _off})


## Back to a clear day with nothing going on.
func _calm() -> void:
	DebugConsole.execute("storm stop")
	DebugConsole.execute("weather clear now")
	DebugConsole.execute("fog auto")
	DebugConsole.execute("fire clear")
	DebugConsole.execute("time 10")


# --- Situations -------------------------------------------------------------

## The start of the route, not moving.
func _still() -> void:
	_to_route()
	await _measure("still", 10.0, func(_dt: float) -> void: pass)


## Over woods by day at 40 m/s (a sprinting adult), 60 m up.
func _flight() -> void:
	_to_route()
	await _measure("flight", 40.0, _fly.bind(40.0))


## The same at 75 m/s: the fastest a dragon goes.
func _flight_fast() -> void:
	_to_route()
	await _measure("flight_fast", 30.0, _fly.bind(75.0))


## At a walking dragon's height in the redwoods, a low sun, 8 m/s.
func _woods() -> void:
	DebugConsole.execute("time 8")
	if _to_biome("redwood", 5.0):
		await _measure("woods", 20.0, _walk.bind(8.0))


## The same on a foggy night.
func _fog() -> void:
	DebugConsole.execute("time 1")
	DebugConsole.execute("fog 1")
	if _to_biome("redwood", 5.0):
		await _measure("fog", 20.0, _walk.bind(8.0))


func _rain() -> void:
	DebugConsole.execute("weather rain now")
	_to_route()
	await _measure("rain", 20.0, _fly.bind(40.0))


## Inside a full-grown storm over the route.
func _storm() -> void:
	_to_route()
	main().session.teleport_local(Vector3(ROUTE.x, _ground(ROUTE.x, ROUTE.y) + 3.0, ROUTE.y))
	await wait_seconds(0.5)
	note("storm_said", DebugConsole.execute("storm here"))
	await _measure("storm", 30.0, _fly.bind(40.0))


## A dragon circling an awake castle (the big style) with its farms, close
## enough that the archers and catapults fight it.
func _castle() -> void:
	main().set_freecam(false)
	var d := dragon()
	var site: CastleSite = null
	for s in world().castle_sites().near(d.global_position, 9000.0):
		if s.def.id == &"castle" and (site == null or CastleSites.flat(s.centre, d.global_position) < CastleSites.flat(site.centre, d.global_position)):
			site = s
	check(site != null, "A big castle within 9 km")
	if site == null:
		return
	var c := site.centre
	main().session.teleport_local(c + Vector3(100.0, 60.0, 0.0))
	_each_frame = func(_dt: float) -> void:
		var flat := Vector2(d.global_position.x - c.x, d.global_position.z - c.z)
		# Round it, pulled in when too far out; the camera looks at the castle.
		var want := flat.orthogonal().normalized() - flat.normalized() * clampf((flat.length() - 100.0) / 40.0, -0.8, 1.5)
		d.input.look_yaw = atan2(-want.x, -want.y)
		main().dragon_camera.yaw = atan2(flat.x, flat.y)
		d.input.move = Vector2(0.0, 1.0)
		d.input.flap = d.global_position.y < c.y + 55.0
	await _measure("castle", 30.0, func(_dt: float) -> void: pass)
	note("castle_distance_m", snappedf(CastleSites.flat(d.global_position, c), 1.0))
	_each_frame = Callable()
	d.input.clear()
	note("castle_garrison", DebugConsole.execute("garrison"))


## Many animals and dragons in view of a dragon on the ground.
func _crowd() -> void:
	main().set_freecam(false)
	var d := dragon()
	main().session.teleport_local(Vector3(ROUTE.x, _ground(ROUTE.x, ROUTE.y) + 3.0, ROUTE.y))
	await wait_for_ground(ROUTE.x, ROUTE.y)
	await wait_seconds(2.0)
	for line: String in ["spawn deer 30 40", "spawn rabbit 20 25", "spawn wolf 10 60", "npc fire adult 30", "npc water adult 35",
			"npc ice adult 40", "npc earth adult 45", "npc fire juvenile 20", "npc ice juvenile 22"]:
		DebugConsole.execute(line)
	main().dragon_camera.yaw = d.heading()
	await _measure("crowd", 20.0, func(_dt: float) -> void: pass)
	DebugConsole.execute("npc clear")


## Woods burning in front of the camera.
func _wildfire() -> void:
	main().set_freecam(false)
	if not _dragon_to_biome("forest"):
		return
	var d := dragon()
	await wait_for_ground(d.global_position.x, d.global_position.z)
	await wait_seconds(3.0)
	main().dragon_camera.yaw = d.heading()
	await _settle()
	DebugConsole.execute("fire spread 6")
	for dist in range(10, 100, 6):
		DebugConsole.execute("fire tree %d" % dist)
	await wait_seconds(20.0)  # it spreads
	await _measure("wildfire", 20.0, func(_dt: float) -> void: pass, false)
	note("wildfire_said", DebugConsole.execute("fire"))


# --- Moving ------------------------------------------------------------------

func _ground(x: float, z: float) -> float:
	return maxf(world().shape.height_at(x, z), TerrainShape.SEA_LEVEL)


func _to_route() -> void:
	var cam := camera()
	cam.global_position = Vector3(ROUTE.x, _ground(ROUTE.x, ROUTE.y) + 60.0, ROUTE.y)
	cam.aim_at(cam.global_position + ROUTE_DIR * 100.0 + Vector3(0.0, -10.0, 0.0))


func _to_biome(id: String, up: float) -> bool:
	var spot := world().biomes.find(world().shape, StringName(id), ROUTE)
	check(spot != Vector2.INF, "%s near the route" % id)
	if spot == Vector2.INF:
		return false
	var cam := camera()
	cam.global_position = Vector3(spot.x, _ground(spot.x, spot.y) + up, spot.y)
	cam.aim_at(cam.global_position + ROUTE_DIR * 100.0)
	return true


func _dragon_to_biome(id: String) -> bool:
	var spot := world().biomes.find(world().shape, StringName(id), ROUTE)
	check(spot != Vector2.INF, "%s near the route" % id)
	if spot == Vector2.INF:
		return false
	main().session.teleport_local(Vector3(spot.x, _ground(spot.x, spot.y) + 3.0, spot.y))
	return true


func _fly(dt: float, speed: float) -> void:
	var cam := main().free_camera
	var p := cam.global_position + ROUTE_DIR * speed * dt
	p.y = lerpf(p.y, _ground(p.x + ROUTE_DIR.x * 75.0, p.z + ROUTE_DIR.z * 75.0) + 60.0, minf(dt, 1.0))
	cam.global_position = p


func _walk(dt: float, speed: float) -> void:
	var cam := main().free_camera
	var p := cam.global_position + ROUTE_DIR * speed * dt
	p.y = _ground(p.x, p.z) + 5.0
	cam.global_position = p


# --- Measuring ---------------------------------------------------------------

## Waits until trees, grass and terrain are all there and nothing new comes.
func _settle() -> bool:
	var w := world()
	var t0 := Time.get_ticks_msec()
	await wait_seconds(3.0)
	var blocks := -1
	while Time.get_ticks_msec() - t0 < LOAD_LIMIT * 1000.0:
		var now := w.terrain.debug_get_mesh_block_count()
		if now == blocks and (w.flora_layer == null or w.flora_layer.is_settled()) and (_off.has("grass") or w.grass_layer.is_settled()):
			return true
		blocks = now
		await wait_seconds(2.0)
	return false


func _measure(label: String, seconds: float, steer: Callable, settle: bool = true) -> void:
	var t0 := Time.get_ticks_msec()
	var steady := await _settle() if settle else true
	var load_s := (Time.get_ticks_msec() - t0) / 1000.0
	if _args.has("seconds"):
		seconds = str(_args["seconds"]).to_float()
	var w := world()
	PerfStats.reset()
	probe.begin()
	var elapsed := 0.0
	var last := Time.get_ticks_usec()
	var draws := 0.0
	var prims := 0.0
	var n := 0
	while elapsed < seconds:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1000000.0
		last = now
		elapsed += dt
		steer.call(dt)
		n += 1
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var out := FrameProbe.summary(probe.end())
	out["loaded_first"] = steady
	out["window"] = str(DisplayServer.window_get_size())
	out["load_s"] = snappedf(load_s, 0.1)
	out["draw_calls"] = roundi(draws / n)
	out["primitives"] = roundi(prims / n)
	out["video_mb"] = roundi(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)
	out["nodes"] = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	out["mesh_blocks"] = w.terrain.debug_get_mesh_block_count()
	var sim := main().session.fauna.sim
	out["animals"] = sim.creatures.size() if sim != null else -1  # a client has none
	out["npc_dragons"] = main().session.npcs.size()
	if w.flora_layer != null:
		out["tree_multimeshes"] = w.flora_layer.tier_stats(1).nodes
	out["parts"] = _top_parts()
	note(label, out)
	print("[perf] %s: avg %.2f p50 %.2f p99 %.2f worst %.1f ms, over 16.7 ms %.1f/s, over 33 ms %.2f/s | process %.2f deferred %.2f draw %.2f physics %.2f | render cpu %.2f gpu %.2f | %d draws, loaded %s in %.0f s" % [
			label, out["avg_ms"], out["p50_ms"], out["p99_ms"], out["worst_ms"], out["over_16_7_per_s"], out["over_33_per_s"],
			out["avg_process"], out["avg_deferred"], out["avg_draw"], out["avg_physics"], out["avg_cpu_render"], out["avg_gpu"], out["draw_calls"], steady, load_s])
	if _args.has("shots"):
		await screenshot(label)


## The heaviest parts: name -> [ms a second, worst call in ms].
func _top_parts() -> Dictionary:
	var r := PerfStats.report()
	var names := r.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return r[a]["ms_per_s"] > r[b]["ms_per_s"])
	var out := {}
	for name: String in names.slice(0, 24):
		out[name] = [r[name]["ms_per_s"], snappedf(r[name]["max_us"] / 1000.0, 0.01)]
	return out

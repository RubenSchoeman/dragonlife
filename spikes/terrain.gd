extends Scenario
## Phase 0 spikes (a), (b), (c): LOD terrain load + frame time, runtime dig,
## collision update. Run windowed for (a)/(b) and headless for (c):
##   tools/screenshot.sh spikes/terrain      tools/run_scenario.sh spikes/terrain

const VIEW_DISTANCE := 2048
const DIG_RADIUS := 5.0

var terrain: VoxelLodTerrain
var cam: Camera3D


func timeout_seconds() -> float:
	return 180.0


func run() -> void:
	get_tree().current_scene.queue_free()
	if not is_headless():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.75, 0.95)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.55, 0.6)
	env.environment.fog_enabled = true
	env.environment.fog_light_color = Color(0.55, 0.75, 0.95)
	env.environment.fog_density = 0.0006
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, 30.0, 0.0)
	add_child(sun)

	var noise := FastNoiseLite.new()
	noise.seed = 1234
	noise.frequency = 0.003
	noise.fractal_octaves = 5
	var generator := VoxelGeneratorNoise.new()
	generator.noise = noise
	generator.height_start = -150.0
	generator.height_range = 500.0

	terrain = VoxelLodTerrain.new()
	terrain.generator = generator
	terrain.mesher = VoxelMesherTransvoxel.new()
	terrain.view_distance = VIEW_DISTANCE
	terrain.lod_count = 7
	terrain.lod_distance = 64.0
	terrain.mesh_block_size = 32
	terrain.generate_collisions = true
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.4, 0.6, 0.35)
	mat.roughness = 1.0
	terrain.material = mat
	add_child(terrain)

	cam = Camera3D.new()
	cam.far = VIEW_DISTANCE * 1.5
	cam.position = Vector3(0.0, 200.0, 0.0)
	add_child(cam)
	cam.current = true
	var viewer := VoxelViewer.new()
	viewer.view_distance = VIEW_DISTANCE
	viewer.requires_collisions = true
	cam.add_child(viewer)

	# --- Wait for collision under the camera -------------------------------
	var t0 := Time.get_ticks_msec()
	var ground := await _wait_ground(Vector3(0.0, 0.0, 0.0), 60.0, -INF)
	check(ground != Vector3.INF, "Terrain collision should appear under the viewer")
	if ground == Vector3.INF:
		return
	note("first_collision_ms", Time.get_ticks_msec() - t0)
	note("ground_y", ground.y)

	cam.position = ground + Vector3(0.0, 25.0, 0.0)
	cam.look_at(ground + Vector3(200.0, 0.0, 200.0))
	await wait_seconds(15.0)  # let far LODs stream in
	note("full_view_settle_s", 15.0)
	note("mesh_blocks", terrain.debug_get_mesh_block_count())
	note("data_blocks", terrain.debug_get_data_block_count())

	# --- (a) frame time, static and while flying ---------------------------
	if not is_headless():
		var still := await _measure(200, Vector3.ZERO)
		note("still_avg_ms", still[0])
		note("still_max_ms", still[1])
		await screenshot("vista")
		var fly := await _measure(600, Vector3(40.0, 0.0, 40.0))
		note("fly40ms_avg_ms", fly[0])
		note("fly40ms_max_ms", fly[1])
		cam.position.y += 150.0
		cam.look_at(cam.position + Vector3(300.0, -150.0, 300.0))
		await wait_seconds(6.0)
		await screenshot("high")

	# --- (b)/(c) dig and collision update -----------------------------------
	var xz := Vector3(cam.position.x, 0.0, cam.position.z)
	ground = await _wait_ground(xz, 30.0, -INF)
	check(ground != Vector3.INF, "Collision should exist under the new position")
	if ground == Vector3.INF:
		return
	cam.position = ground + Vector3(8.0, 10.0, 8.0)
	cam.look_at(ground)
	await wait_seconds(3.0)
	ground = await _wait_ground(xz, 10.0, -INF)

	var tool := terrain.get_voxel_tool()
	tool.channel = VoxelBuffer.CHANNEL_SDF
	var editable := tool.is_area_editable(AABB(ground - Vector3.ONE * 8.0, Vector3.ONE * 16.0))
	note("area_editable", editable)
	var sdf_before: float = tool.get_voxel_f(Vector3i(ground - Vector3(0.0, 2.0, 0.0)))
	tool.mode = VoxelTool.MODE_REMOVE
	var dig_t0 := Time.get_ticks_msec()
	tool.do_sphere(ground, DIG_RADIUS)
	var sdf_after: float = tool.get_voxel_f(Vector3i(ground - Vector3(0.0, 2.0, 0.0)))
	note("sdf_before", sdf_before)
	note("sdf_after", sdf_after)
	check(sdf_before < 0.0 and sdf_after > 0.0, "Voxel under the surface should change from solid to air")

	var dug := await _wait_ground(xz, 10.0, ground.y - DIG_RADIUS * 0.6)
	check(dug != Vector3.INF, "Collision should drop after digging")
	note("collision_update_ms", Time.get_ticks_msec() - dig_t0)
	if dug != Vector3.INF:
		note("dig_depth", ground.y - dug.y)
	await wait_frames(10)
	await screenshot("dig")


## Raycasts down at xz until something is hit below `below_y`. Returns Vector3.INF on timeout.
func _wait_ground(xz: Vector3, timeout: float, below_y: float) -> Vector3:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
		var space := terrain.get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(xz + Vector3(0.0, 2000.0, 0.0), xz + Vector3(0.0, -2000.0, 0.0))
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and (below_y == -INF or hit["position"].y < below_y):
			return hit["position"]
	return Vector3.INF


func _measure(frames: int, velocity: Vector3) -> Array:
	var total := 0.0
	var worst := 0.0
	var last := Time.get_ticks_usec()
	for i in frames:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		cam.position += velocity * (ms / 1000.0)
		total += ms
		worst = maxf(worst, ms)
	return [snappedf(total / frames, 0.01), snappedf(worst, 0.01)]

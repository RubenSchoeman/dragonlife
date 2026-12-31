extends SceneTree
## Spike (docs/PERFORMANCE.md, "Postponed: terrain collision"): our own small
## collision pieces. Voxels copied and meshed on a worker thread, only the shape
## made on the main one; rays compare the ground with the engine's collision.
## Run: godot --headless -s spikes/own_collision.gd
var out := PackedVector3Array()
var worker_ms := 0.0
func _init() -> void:
	_go.call_deferred()
var copy_w := 0.0
func _work(m: VoxelMesherTransvoxel, b: VoxelBuffer, tool: VoxelTool, at: Vector3i) -> void:
	var t := Time.get_ticks_usec()
	tool.copy(at, b, 1 << VoxelBuffer.CHANNEL_SDF)
	copy_w = (Time.get_ticks_usec() - t) / 1000.0
	var mesh := m.build_mesh(b, [])
	out = PackedVector3Array() if mesh == null else mesh.get_faces()
	worker_ms = (Time.get_ticks_usec() - t) / 1000.0
func _stat(name: String, a: Array) -> void:
	a.sort()
	var s := 0.0
	for v: float in a: s += v
	print("%s: n %d avg %.3f p90 %.3f max %.3f" % [name, a.size(), s / maxi(a.size(), 1), a[int(a.size() * 0.9)], a[-1]])
func _go() -> void:
	await process_frame
	var s := TerrainShape.new(1)
	var t := VoxelLodTerrain.new()
	t.generator = TerrainGraphBuilder.build(s)
	var m := VoxelMesherTransvoxel.new(); m.edge_clamp_margin = 0.0
	t.mesher = m
	t.view_distance = 512; t.lod_count = 5; t.lod_distance = 96; t.mesh_block_size = 32
	t.generate_collisions = true; t.collision_lod_count = 1; t.full_load_mode_enabled = true
	root.add_child(t)
	var c := Vector3(1040, 0, 1040)
	for i in 200:
		if s.height_at(c.x, c.z) > 20.0: break
		c.x += 64
	c.y = s.height_at(c.x, c.z)
	var v := VoxelViewer.new(); v.view_distance = 512; v.requires_collisions = true
	v.position = c + Vector3.UP * 5
	root.add_child(v)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 25000 and not t.is_area_meshed(AABB(c - Vector3.ONE * 30, Vector3.ONE * 60), 0): await process_frame
	await create_timer(5.0).timeout
	print("loaded after ", Time.get_ticks_msec() - t0, " ms, ground ", c)
	var tool := t.get_voxel_tool()
	tool.channel = VoxelBuffer.CHANNEL_SDF
	tool.mode = VoxelTool.MODE_REMOVE
	tool.do_sphere(c + Vector3(3, 0, 3), 5.0)
	await create_timer(1.0).timeout
	for n: int in [8, 16]:
		var copy_ms := []; var work_ms := []; var set_ms := []; var err := []; var missing := 0; var rays := 0
		var bo := Vector3i((c / n).floor()) * n
		for dx in range(-2, 2):
			for dz in range(-2, 2):
				for dy in range(-1, 2):
					var o := bo + Vector3i(dx, dy, dz) * n
					var b := VoxelBuffer.new(); b.create(n + 3, n + 3, n + 3)
					b.set_channel_depth(VoxelBuffer.CHANNEL_SDF, VoxelBuffer.DEPTH_16_BIT)
					var a := Time.get_ticks_usec()
					var id := WorkerThreadPool.add_task(_work.bind(m, b, tool, o - Vector3i.ONE))
					while not WorkerThreadPool.is_task_completed(id): await process_frame
					WorkerThreadPool.wait_for_task_completion(id)
					work_ms.append(worker_ms)
					copy_ms.append(copy_w)
					if out.is_empty(): continue
					a = Time.get_ticks_usec()
					var sh := ConcavePolygonShape3D.new(); sh.set_faces(out)
					set_ms.append((Time.get_ticks_usec() - a) / 1000.0)
					var body := StaticBody3D.new(); body.collision_layer = 1 << 9
					var cs := CollisionShape3D.new(); cs.shape = sh; body.add_child(cs)
					body.position = Vector3(o); root.add_child(body)
		await physics_frame
		await physics_frame
		var sp := root.world_3d.direct_space_state
		for i in range(-n * 2 + 1, n * 2 - 1):
			for k in range(-n * 2 + 1, n * 2 - 1):
				var x := bo.x + i + 0.37; var z := bo.z + k + 0.61
				var q := PhysicsRayQueryParameters3D.create(Vector3(x, bo.y + 2 * n - 0.1, z), Vector3(x, bo.y - n + 0.1, z), 1)
				var h1 := sp.intersect_ray(q)
				q.collision_mask = 1 << 9
				var h2 := sp.intersect_ray(q)
				if h1.is_empty() != h2.is_empty(): missing += 1
				elif not h1.is_empty(): rays += 1; err.append(absf(h1["position"].y - h2["position"].y))
		print("--- pieces of %d m" % n)
		_stat("worker, copy voxels (part of the next) ms", copy_ms); _stat("worker, mesh ms", work_ms); _stat("main thread, make shape ms", set_ms)
		_stat("height difference from the engine's collision, m", err)
		print("rays compared ", rays, ", only one of the two hit ", missing)
		for ch in root.get_children():
			if ch is StaticBody3D: ch.free()
	quit()

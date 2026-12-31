extends SceneTree
## Spike (docs/PERFORMANCE.md, "Postponed: terrain collision"): what one block
## of ground collision costs the main thread. Set `physics/3d/physics_engine` or
## `physics/3d/run_on_separate_thread` in a copy of the project to compare.
## Run: godot --headless -s spikes/collision_shape_time.gd
func _init() -> void:
	_go.call_deferred()
func _faces(g: VoxelGenerator, m: VoxelMesherTransvoxel, o: Vector3i, n: int) -> PackedVector3Array:
	var b := VoxelBuffer.new()
	b.create(n + 3, n + 3, n + 3)
	b.set_channel_depth(VoxelBuffer.CHANNEL_SDF, VoxelBuffer.DEPTH_16_BIT)
	g.generate_block(b, o - Vector3i.ONE, 0)
	var mesh := m.build_mesh(b, [])
	return PackedVector3Array() if mesh == null else mesh.get_faces()
func _row(name: String, ms: Array, tris: Array) -> void:
	ms.sort()
	var s := 0.0
	for v: float in ms: s += v
	var t := 0
	for v: int in tris: t += v
	print("%s: n %d avg %.3f median %.3f p90 %.3f max %.3f ms, avg triangles %d" % [name, ms.size(), s / ms.size(), ms[ms.size() / 2], ms[int(ms.size() * 0.9)], ms[-1], t / maxi(tris.size(), 1)])
func _go() -> void:
	await process_frame
	print("engine setting: ", ProjectSettings.get_setting("physics/3d/physics_engine"))
	var s := TerrainShape.new(1)
	var g := TerrainGraphBuilder.build(s)
	var m := VoxelMesherTransvoxel.new()
	m.edge_clamp_margin = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var spots: Array[Vector2i] = []
	while spots.size() < 120:
		var x := rng.randi_range(-190, 190) * 32
		var z := rng.randi_range(-190, 190) * 32
		if s.height_at(x + 16, z + 16) > 5.0: spots.append(Vector2i(x, z))
	var space := root.world_3d.space
	for n: int in [32, 16]:
		var set_ms := []; var body_ms := []; var tris := []; var hm := []
		for p in spots:
			var y := floori(s.height_at(p.x + n / 2, p.y + n / 2) / n) * n
			var f := _faces(g, m, Vector3i(p.x, y, p.y), n)
			if f.is_empty(): continue
			tris.append(f.size() / 3)
			var t0 := Time.get_ticks_usec()
			var sh := ConcavePolygonShape3D.new()
			sh.set_faces(f)
			sh.margin = 0.04
			var t1 := Time.get_ticks_usec()
			var b := PhysicsServer3D.body_create()
			PhysicsServer3D.body_set_mode(b, PhysicsServer3D.BODY_MODE_STATIC)
			PhysicsServer3D.body_set_space(b, space)
			PhysicsServer3D.body_add_shape(b, sh.get_rid())
			PhysicsServer3D.body_set_state(b, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis(), Vector3(p.x, y, p.y)))
			var t2 := Time.get_ticks_usec()
			set_ms.append((t1 - t0) / 1000.0); body_ms.append((t2 - t1) / 1000.0)
			await physics_frame
			var hits := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x + n / 2, y + n + 1, p.y + n / 2), Vector3(p.x + n / 2, y - 1, p.y + n / 2)))
			if hits.is_empty() and tris.size() < 4: print("  no ray hit at ", p)
			PhysicsServer3D.free_rid(b)
			await process_frame
			var hs := HeightMapShape3D.new()
			var d := PackedFloat32Array(); d.resize((n + 1) * (n + 1)); d.fill(3.0)
			t0 = Time.get_ticks_usec()
			hs.map_width = n + 1; hs.map_depth = n + 1; hs.map_data = d
			hm.append((Time.get_ticks_usec() - t0) / 1000.0)
		_row("block %d m, make shape" % n, set_ms, tris)
		_row("block %d m, put in world" % n, body_ms, tris)
		_row("block %d m, height map instead" % n, hm, tris)
	quit()

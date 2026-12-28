extends SceneTree
## Spike: time to generate voxel blocks round the surface and underground.

func _init() -> void:
	var s := TerrainShape.new(1)
	var g := TerrainGraphBuilder.build(s)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var origins: Array[Vector3i] = []
	while origins.size() < 400:
		var x := rng.randi_range(-6000, 6000)
		var z := rng.randi_range(-6000, 6000)
		var h := s.height_at(x, z)
		if h < 10.0:
			continue
		origins.append(Vector3i(x, int(h) - rng.randi_range(-16, 240), z))
	for lod in [0, 2]:
		var t0 := Time.get_ticks_usec()
		for o in origins:
			var b := VoxelBuffer.new()
			b.create(16, 16, 16)
			b.set_channel_depth(VoxelBuffer.CHANNEL_SDF, VoxelBuffer.DEPTH_16_BIT)
			g.generate_block(b, o, lod)
		print("lod %d: %.3f ms per 16^3 block" % [lod, (Time.get_ticks_usec() - t0) / 1000.0 / origins.size()])
	quit()

extends GutTest
## Parity between the voxel graph and the GDScript formulas in TerrainShape.

const SIZE := 8


func test_graph_compiles() -> void:
	assert_not_null(TerrainGraphBuilder.build(TerrainShape.new(1)))


func test_graph_matches_terrain_shape() -> void:
	var shape := TerrainShape.new(3)
	var generator := TerrainGraphBuilder.build(shape)
	assert_not_null(generator)
	if generator == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var compared := 0
	var worst := 0.0
	for block in 120:
		# Pick blocks that straddle the surface or sit a little below it, so
		# both ground and caves are covered.
		var x := rng.randi_range(-6000, 6000)
		var z := rng.randi_range(-6000, 6000)
		var h := shape.height_at(x, z)
		var origin := Vector3i(x, int(h) - rng.randi_range(0, 200), z)
		var buffer := VoxelBuffer.new()
		buffer.create(SIZE, SIZE, SIZE)
		buffer.set_channel_depth(VoxelBuffer.CHANNEL_SDF, VoxelBuffer.DEPTH_32_BIT)
		generator.generate_block(buffer, origin, 0)
		for i in 24:
			var p := Vector3i(rng.randi_range(0, SIZE - 1), rng.randi_range(0, SIZE - 1), rng.randi_range(0, SIZE - 1))
			var got := buffer.get_voxel_f(p.x, p.y, p.z, VoxelBuffer.CHANNEL_SDF)
			var w := origin + p
			var want := shape.sdf_at(w.x, w.y, w.z)
			# The generator may clamp values far from the surface; compare near it.
			if absf(want) < 4.0:
				compared += 1
				worst = maxf(worst, absf(got - want))
	gut.p("compared %d voxels, worst difference %.4f" % [compared, worst])
	assert_gt(compared, 200)
	assert_lt(worst, 0.05, "graph and TerrainShape should agree")

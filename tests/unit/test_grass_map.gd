extends GutTest
## GrassMap.build_block: forest grows grass, other biomes and water none;
## GrassLayer.build_mesh: blade layout.

var shape: TerrainShape
var biomes: BiomeSet


func before_all() -> void:
	shape = TerrainShape.new(1)
	biomes = BiomeSet.load_content()


func _share(result: Dictionary) -> float:
	var raw: PackedFloat32Array = result["raw"]
	var n := 0
	for i in range(0, raw.size(), 4):
		if raw[i + 1] > 0.0:
			n += 1
	return float(n) / (raw.size() / 4)


func test_only_forests_and_plains_set_grass() -> void:
	for def in biomes.all():
		if def.id in [&"forest", &"plains", &"redwood"]:
			assert_gt(def.grass_density, 0.0, "%s has grass" % def.id)
		else:
			assert_eq(def.grass_density, 0.0, "%s has none yet" % def.id)


func _biome(x: float, z: float) -> StringName:
	var s := shape.sample(x, z)
	return biomes.classify(s[0], s[1], s[2], s[3]).id


## How many of the four WorldMap grid points round (x, z) are forest (the
## grass is blended from them, as the terrain's ground colour).
func _forest_corners(x: float, z: float) -> int:
	return _corners_in(x, z, [&"forest"])


## The same for every biome with grass.
func _grassy_corners(x: float, z: float) -> int:
	return _corners_in(x, z, [&"forest", &"plains", &"redwood"])


func _corners_in(x: float, z: float, ids: Array) -> int:
	var gx := floorf((x - 16.0) / 32.0)
	var gz := floorf((z - 16.0) / 32.0)
	var n := 0
	for o: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		if _biome((gx + o.x) * 32.0 + 16.0, (gz + o.y) * 32.0 + 16.0) in ids:
			n += 1
	return n


## Every texel of the blocks round `spot`: grass where its biome is forest on
## flat dry ground, none away from it. Returns [forest texels with grass, others].
func _check_blocks(spot: Vector2) -> Array:
	var grassy := 0
	var other := 0
	var centre := GrassMap.block_of(spot.x, spot.y)
	for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, -1)]:
		var b: Vector2i = centre + d
		var r := GrassMap.build_block(shape, biomes, b)
		var raw: PackedFloat32Array = r["raw"]
		var root: PackedByteArray = r["root"]
		for row in range(0, 32, 3):
			for col in range(0, 32, 3):
				var i := (row * 32 + col) * 4
				var x := b.x * GrassMap.BLOCK + (col + 0.5) * GrassMap.TEXEL
				var z := b.y * GrassMap.BLOCK + (row + 0.5) * GrassMap.TEXEL
				assert_almost_eq(raw[i], shape.height_at(x, z), 0.01, "the ground height at the texel centre")
				var h := raw[i]
				var corners := _forest_corners(x, z)
				if _grassy_corners(x, z) == 0:
					assert_eq(raw[i + 1], 0.0, "no grass in %s away from forest" % _biome(x, z))
					other += 1
				elif corners == 4 and h > 1.0 and shape.slope_at(x, z, h) < 0.3 and not _cave_mouth(x, z, h):
					assert_gt(raw[i + 1], 0.0, "grass on flat forest at %.0f %.0f" % [x, z])
					assert_almost_eq(raw[i + 2], 0.6, 0.001, "forest blade height")
					assert_eq(root[i + 3], 255)
					grassy += 1
	return [grassy, other]


## A cave opens under the texel (no grass over a cave mouth).
func _cave_mouth(x: float, z: float, h: float) -> bool:
	return shape.sdf_with_height(x, h - 1.5, z, h, shape.sample(x, z)[4]) > 0.0


func test_grass_grows_in_forest_only() -> void:
	# Seed 1 starts on a forest edge at the origin.
	var counts := _check_blocks(Vector2(0, 0))
	var spot := biomes.find(shape, &"forest", Vector2(2000, 2000))
	assert_ne(spot, Vector2.INF)
	var more := _check_blocks(spot)
	assert_gt(counts[0] + more[0], 30, "flat forest texels checked")
	assert_gt(counts[1], 10, "other biomes' texels checked")


func test_other_biomes_grow_none() -> void:
	for id in [&"desert", &"snow", &"coast"]:
		var spot := biomes.find(shape, id, Vector2.ZERO)
		assert_ne(spot, Vector2.INF, "a %s near the start" % id)
		# Step into the biome, away from any forest edge.
		var found := false
		for step in 40:
			var q := spot + Vector2(step * 32.0, 0.0)
			if _biome(q.x, q.y) == id and _grassy_corners(q.x, q.y) == 0:
				var b := GrassMap.block_of(q.x, q.y)
				var raw: PackedFloat32Array = GrassMap.build_block(shape, biomes, b)["raw"]
				var col := floori((q.x - b.x * GrassMap.BLOCK) / GrassMap.TEXEL)
				var row := floori((q.y - b.y * GrassMap.BLOCK) / GrassMap.TEXEL)
				assert_eq(raw[(row * 32 + col) * 4 + 1], 0.0, "no grass in %s" % id)
				found = true
				break
		assert_true(found, "a %s spot away from forest" % id)


func test_no_grass_in_the_sea() -> void:
	var sea := shape.find_water(Vector2.ZERO, 10.0)
	var r := GrassMap.build_block(shape, biomes, GrassMap.block_of(sea.x, sea.y))
	assert_lt(_share(r), 0.05)


func test_wanted_blocks_never_share_a_slot() -> void:
	assert_lt(GrassMap.REACH_BLOCKS * 2 + 1, GrassMap.SLOTS + 1)
	assert_eq(GrassMap.BLOCK, FloraScatter.CELL, "the flora's exclusion lists are per 64 m cell")


func test_blade_mesh() -> void:
	var mesh := GrassLayer.build_mesh(48)
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	assert_eq(verts.size(), 48 * 3)
	for v in verts:
		assert_true(v.x >= 0.0 and v.x <= GrassRules.TILE and v.z >= 0.0 and v.z <= GrassRules.TILE and v.y == 0.0)
	assert_eq(uv2[0].x, 0.0, "first blade ranks first")
	assert_lt(uv2[47 * 3].x, 48.0 / GrassRules.TILE_BLADES, "ranks follow the order")
	# A prefix is an even spread: every 4 m quarter of the tile has blades.
	var quarters := {}
	for i in range(0, verts.size(), 3):
		quarters[Vector2i(int(verts[i].x / 8.0), int(verts[i].z / 8.0))] = true
	assert_eq(quarters.size(), 4)
	# The same blades in the same order at every level.
	var small := GrassLayer.build_mesh(12).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
	assert_eq(small[0], verts[0])
	assert_eq(small[33], verts[33])


func test_plains_grow_long_grass_in_patches() -> void:
	# A plains spot away from forest: several blocks of it.
	var spot := biomes.find(shape, &"plains", Vector2(1500, -1500))
	assert_ne(spot, Vector2.INF)
	var tall := 0
	var short := 0
	var bare := 0
	var n := 0
	for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 0)]:
		var b: Vector2i = GrassMap.block_of(spot.x, spot.y) + d
		var raw: PackedFloat32Array = GrassMap.build_block(shape, biomes, b)["raw"]
		for row in 32:
			for col in 32:
				var i := (row * 32 + col) * 4
				var x := b.x * GrassMap.BLOCK + (col + 0.5) * GrassMap.TEXEL
				var z := b.y * GrassMap.BLOCK + (row + 0.5) * GrassMap.TEXEL
				if _corners_in(x, z, [&"plains"]) < 4 or raw[i] < 1.0 or shape.slope_at(x, z, raw[i]) > 0.4:
					continue
				n += 1
				if raw[i + 1] <= 0.0:
					bare += 1
				elif raw[i + 2] > 1.0:
					tall += 1
				elif raw[i + 2] < 0.6:
					short += 1
	assert_gt(n, 500, "flat plains texels checked")
	assert_between(float(tall) / n, 0.2, 0.7, "long grass in patches (%d of %d)" % [tall, n])
	assert_gt(float(short) / n, 0.15, "short grass between the patches (%d of %d)" % [short, n])
	assert_lt(float(bare) / n, 0.1, "the between grass is sparse, not gone")


## Tile lists (worked out on a worker thread): tiles with grass in reach, each
## in its sector and at its distance's detail level, none past the reach.
func test_list_tiles() -> void:
	var full := PackedFloat32Array()
	full.resize(GrassMap.TILES_PER_BLOCK * GrassMap.TILES_PER_BLOCK)
	full.fill(1.0)
	var one := PackedFloat32Array()
	one.resize(full.size())
	one[0] = 0.5
	var blocks := {
		Vector2i(0, 0): [full, 0.0, 4.0],
		Vector2i(-1, 0): [one, 1.0, 2.0],  # one grassy tile, corner at (-64, 0)
		Vector2i(20, 0): [full, 0.0, 0.0],  # past the reach
	}
	var out := GrassLayer.list_tiles(blocks, Vector3(8.0, 3.0, 8.0), 400.0)
	assert_eq(out["tiles"], full.size() + 1, "every grassy tile in reach, once")
	var plants := 0
	var here := 0
	for key: Vector3i in out["lists"]:
		var buf: PackedFloat32Array = out["lists"][key]
		plants += buf.size() / 12
		assert_true(out["heights"].has(Vector2i(key.x, key.y)), "its sector has heights")
		if key == Vector3i(0, 0, 0):
			here = buf.size() / 12
	assert_eq(plants, out["tiles"], "one transform a tile")
	assert_gt(here, 0, "full detail where the camera is")
	var far: PackedFloat32Array = out["lists"][Vector3i(-1, 0, GrassRules.level_for(56.0))]
	assert_almost_eq(far[3], 64.0, 0.001, "placed from its sector's corner")
	assert_eq(out["heights"][Vector2i(0, 0)], Vector2(0.0, 4.0))
	assert_eq(GrassLayer.list_tiles(blocks, Vector3(8.0, 900.0, 8.0), 400.0)["tiles"], 0, "nothing drawn from high up")

extends GutTest
## The flat test level's contents (docs/design/test_level.md): the pool, the
## desert patch, the placed plants, and parity between the voxel graph and
## TestLevelShape.

const SIZE := 8


func test_pool_has_a_bed_shallows_and_shore() -> void:
	var c := TestLevelShape.POOL_CENTRE
	var shape := TestLevelShape.new(TestLevelShape.SEED)
	assert_almost_eq(shape.height_at(c.x, c.y), -10.0, 0.001, "a flat bed 10 m down")
	assert_gt(shape.water_depth_at(c.x + 15.0, c.y), 6.0, "deeper than 6 m (fish) round the middle")
	var shallow := shape.water_depth_at(c.x + 30.0, c.y)
	assert_between(shallow, 0.2, 1.5, "shallows a dragon wades in")
	assert_eq(shape.water_depth_at(c.x + 40.0, c.y), 0.0, "a dry shore")
	assert_almost_eq(shape.height_at(c.x + 58.0, c.y), TestLevelShape.GROUND, 0.001, "up to the open ground")
	assert_almost_eq(shape.height_at(0.0, 0.0), TestLevelShape.GROUND, 0.001, "the spawn stays flat")
	assert_lt(shape.slope_at(c.x + 45.0, c.y, shape.height_at(c.x + 45.0, c.y)), 0.6, "the shore can be walked up")


func test_pool_radius_at_depth() -> void:
	for depth in [0.5, 3.0, 8.0]:
		var r := TestLevelShape.pool_radius_at_depth(depth)
		assert_almost_eq(TestLevelShape.pool_height(r), -depth, 0.001)
	assert_eq(TestLevelShape.pool_radius_at_depth(20.0), -1.0, "never that deep")


func test_find_water_reaches_the_pool() -> void:
	var shape := TestLevelShape.new(TestLevelShape.SEED)
	var at := shape.find_water(Vector2.ZERO, 8.0)
	assert_ne(at, Vector2.INF)
	assert_gte(shape.water_depth_at(at.x, at.y), 7.9)
	var inside := TestLevelShape.POOL_CENTRE + Vector2(3.0, 0.0)
	assert_eq(shape.find_water(inside, 3.0), inside, "already in it")
	assert_eq(shape.find_water(Vector2.ZERO, 30.0), Vector2.INF, "nowhere 30 m deep")
	assert_eq(shape.find_water(Vector2(5000.0, 0.0), 3.0, false, 1000.0), Vector2.INF, "too far")


func test_desert_patch_is_the_desert_and_the_rest_is_bare() -> void:
	var shape := TestLevelShape.new(TestLevelShape.SEED)
	var biomes := TestLevelShape.biomes()
	assert_eq(biomes.biome_at(shape, 0.0, 0.0).id, &"test_level")
	assert_eq(biomes.biome_at(shape, 0.0, 130.0).id, &"test_level", "the pool too")
	var desert := biomes.biome_at(shape, 240.0, 0.0)
	assert_eq(desert.id, &"desert")
	assert_true(desert.flora.is_empty(), "no scattered plants there")
	assert_eq(desert.ancient_tree, &"")
	var fire := DragonDef.load_by_id(&"fire")
	assert_true(fire.home_biomes.has(&"desert"), "a fire dragon's home")
	var nest := NestDef.of(&"fire")
	var s := shape.sample(240.0, 0.0)
	assert_gte(s[1], nest.temperature_min, "warm enough for a fire nest")
	var site := NestSites.search(shape, biomes, fire.home_biomes)
	assert_eq(biomes.biome_at(shape, site.x, site.y).id, &"desert", "the fire nest is in the desert patch")
	assert_true(NestSites.has_water_near(shape, site), "with the oasis near (%s)" % site)
	assert_lt(shape.find_water(site, 0.5).distance_to(TestLevelShape.OASIS_CENTRE), 60.0, "its water is the oasis")


func test_plains_patch_round_the_great_oak_with_its_pool() -> void:
	var shape := TestLevelShape.new(TestLevelShape.SEED)
	var biomes := TestLevelShape.biomes()
	var oak: Vector2 = TestLevelShape.ANCIENT_TREES[0]["at"]
	assert_eq(biomes.biome_at(shape, oak.x, oak.y).id, &"plains", "the great oak stands in the plains")
	assert_eq(biomes.biome_at(shape, oak.x + 500.0, oak.y).id, &"test_level", "only round it")
	assert_eq(biomes.biome_at(shape, 0.0, 0.0).id, &"test_level", "the spawn stays bare")
	assert_eq(biomes.biome_at(shape, 240.0, 0.0).id, &"desert", "the desert stays the desert")
	assert_true(DragonDef.load_by_id(&"earth").home_biomes.has(&"plains"), "an earth dragon's land")
	var pool := TestLevelShape.TREE_POOL_CENTRE
	assert_almost_eq(shape.height_at(pool.x, pool.y), -10.0, 0.001, "the tree pool as deep as the first")
	assert_lt(pool.distance_to(oak) - TestLevelShape.pool_radius_at_depth(0.5), 300.0, "water under 300 m from the crown")
	var at := shape.find_water(oak, 1.0)
	assert_lt(at.distance_to(pool), 60.0, "find_water from the oak finds the tree pool")
	assert_lt(shape.find_water(Vector2.ZERO, 1.0).distance_to(TestLevelShape.POOL_CENTRE), 60.0, "and from the spawn the first")


func test_placed_plants_are_scattered_in_their_cells() -> void:
	var shape := TestLevelShape.new(TestLevelShape.SEED)
	var biomes := TestLevelShape.biomes()
	var flora := FloraSet.load_content(biomes)
	var kinds := {}
	for p: Dictionary in TestLevelShape.PLANTS:
		kinds[p["id"]] = int(kinds.get(p["id"], 0)) + 1
	for id: StringName in [&"berry_bush", &"crystal_outcrop", &"fire_pepper_bush", &"frost_berry_bush", &"reed", &"dry_bush", &"oak", &"pine", &"bush"]:
		assert_true(kinds.has(id), "%s placed" % id)
		assert_not_null(flora.get_by_id(id), "%s is real content" % id)
	var found := 0
	var cells := {}
	for p: Dictionary in TestLevelShape.PLANTS:
		cells[FloraScatter.cell_of((p["at"] as Vector2).x, (p["at"] as Vector2).y)] = true
	for cell: Vector2i in cells:
		var out := FloraScatter.scatter(shape, biomes, flora, flora.all(), cell)
		for id: StringName in out:
			found += (out[id] as PackedFloat32Array).size() / FloraScatter.STRIDE
	assert_eq(found, TestLevelShape.PLANTS.size(), "every placed plant, and nothing scattered")
	var reed := TestLevelShape.plants_of(&"reed")[0]
	var depth := TerrainShape.SEA_LEVEL - reed.y
	assert_between(depth, 0.0, (flora.get_by_id(&"reed") as FloraDef).max_water_depth, "reeds in the shallows")
	var finder := FloraFinder.climbable(shape, biomes, flora)
	var oak := TestLevelShape.plants_of(&"oak")[0]
	assert_false(finder.nearest(oak, 2.0).is_empty(), "the oak is a climbable tree")
	# The grove: one flora cell, past the trees' draw distance from the spawn,
	# and the first pine has neighbours within its spread reach.
	var grove := TestLevelShape.plants_of(&"pine") + TestLevelShape.plants_of(&"bush")
	var first := grove[0]
	var near := 0
	for p: Vector3 in grove:
		assert_eq(FloraScatter.cell_of(p.x, p.z), FloraScatter.cell_of(first.x, first.z), "the grove in one cell")
		assert_gt(Vector2(p.x, p.z).length(), FloraLayer.FAR_RADIUS + 64.0, "past the trees' draw distance")
		if p.distance_to(first) <= FireRules.spread_reach(3.0):
			near += 1
	assert_gte(near, 4, "the first pine has neighbours to spread to")


func test_a_real_world_places_nothing() -> void:
	assert_true(TerrainShape.new(1).placed_flora(Vector2i.ZERO).is_empty())
	assert_true(TerrainShape.new(1).placed_ancient_trees().is_empty())
	assert_true(TerrainShape.new(1).placed_territories().is_empty())
	assert_true(TerrainShape.new(1).rolls_sites())


func test_only_the_placed_territory_has_a_wild_dragon() -> void:
	var shape := TestLevelShape.new(TestLevelShape.SEED)
	var species: Array[DragonDef] = []
	species.assign(ContentRegistry.all("dragons"))
	var territories := Territories.new(shape, TestLevelShape.biomes(), species, [], GrowthRules.stages())
	var placed: Dictionary = TestLevelShape.TERRITORIES[0]
	var at: Vector2 = placed["lair"]
	var t := territories.nearest(Vector3.ZERO, 4000.0)
	assert_not_null(t, "the placed territory is the nearest")
	if t == null:
		return
	assert_almost_eq(Vector2(t.lair.x, t.lair.z).distance_to(at), 0.0, 0.001, "its lair where it is placed")
	assert_almost_eq(t.lair.y, TestLevelShape.GROUND, 0.001, "on the ground")
	assert_eq(t.species.id, placed["species"])
	assert_eq(t.stage.id, placed["stage"])
	assert_eq(t.cell, Territories.cell_of(t.lair))
	assert_gt(at.length(), Territories.DESPAWN_RADIUS, "out of reach of the spawn")
	var again := Territories.new(shape, TestLevelShape.biomes(), species, [], GrowthRules.stages()).territory_of(t.cell)
	assert_true(again != null and again.lair == t.lair and again.species == t.species, "the same worked out again")
	var count := 0
	var reach := 6
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			if territories.territory_of(Vector2i(dx, dz)) != null:
				count += 1
	assert_eq(count, TestLevelShape.TERRITORIES.size(), "no other territory within 4.6 km")


func test_only_the_placed_castles_stand() -> void:
	var shape := TestLevelShape.new(TestLevelShape.SEED)
	var castles := CastleSites.new(shape, TestLevelShape.biomes())
	var oak: Vector2 = TestLevelShape.ANCIENT_TREES[0]["at"]
	assert_eq(castles.near(Vector3(oak.x, 0.0, oak.y), 1000.0).size(), 0, "none rolled round the great oak")
	var species: Array[DragonDef] = []
	species.assign(ContentRegistry.all("dragons"))
	var territories := Territories.new(shape, TestLevelShape.biomes(), species, [], GrowthRules.stages())
	for placed: Dictionary in TestLevelShape.CASTLES + TestLevelShape.ZONES:
		var c: Vector2 = placed.get("at", placed.get("centre"))
		assert_null(territories.nearest(Vector3(c.x, 0.0, c.y), 1500.0), "no wild dragon's lair near %s" % c)
	var all := castles.near(Vector3.ZERO, 8000.0)
	assert_eq(all.size(), TestLevelShape.CASTLES.size(), "only the placed ones")
	for placed: Dictionary in TestLevelShape.CASTLES:
		var at: Vector2 = placed["at"]
		var site := castles.site_of(CastleSites.cell_of(at.x, at.y))
		assert_not_null(site, "%s stands" % placed["style"])
		if site == null:
			continue
		assert_eq(site.def.id, placed["style"])
		assert_almost_eq(Vector2(site.centre.x, site.centre.z).distance_to(at), 0.0, 0.001, "where it is placed")
		assert_eq(site.biome, &"plains", "in its plains zone")
	var castle := castles.nearest(Vector3.ZERO, 8000.0)
	assert_eq(castle.def.id, &"castle", "the big castle is the nearest")
	assert_lt(Vector2(castle.centre.x, castle.centre.z).length(), 3000.0, "within a human player's gate range of the spawn")
	var desert_nest := NestSites.search(shape, TestLevelShape.biomes(), DragonDef.load_by_id(&"fire").home_biomes)
	assert_gt(Vector2(castle.centre.x, castle.centre.z).distance_to(desert_nest), RaidRules.SEARCH, "no raids on the fire nest")


func test_placed_castles_get_farms_and_a_castle_road() -> void:
	var shape := TestLevelShape.new(TestLevelShape.SEED)
	var castles := CastleSites.new(shape, TestLevelShape.biomes())
	var farms := FarmSites.new(castles)
	var roads := RoadNet.new(farms)
	for placed: Dictionary in TestLevelShape.CASTLES:
		var at: Vector2 = placed["at"]
		var site := castles.site_of(CastleSites.cell_of(at.x, at.y))
		if site == null:
			continue
		assert_gte(farms.farms_of(site).size(), site.def.farms_min, "%s has its farms" % site.id)
		assert_eq(roads.roads_of(site).size() - roads.castle_roads_of(site).size(), farms.farms_of(site).size(), "a road to each farm")
		assert_eq(roads.castle_roads_of(site).size(), 1, "and one castle road, to the other")


func test_ancient_trees_one_of_each_kind_far_from_the_spawn() -> void:
	var shape := TestLevelShape.new(TestLevelShape.SEED)
	var sites := AncientTreeSites.new(shape, TestLevelShape.biomes())
	var kinds := {}
	var cells := {}
	for placed: Dictionary in TestLevelShape.ANCIENT_TREES:
		var at: Vector2 = placed["at"]
		var cell := AncientTreeSites.cell_of(at.x, at.y)
		assert_false(cells.has(cell), "one tree per cell (%s)" % placed["id"])
		cells[cell] = true
		var s := sites.site_of(cell)
		assert_not_null(s, "%s stands" % placed["id"])
		if s == null:
			continue
		kinds[s.def.id] = true
		assert_almost_eq(Vector2(s.foot.x, s.foot.z).distance_to(at), 0.0, 0.001, "where it is placed")
		assert_almost_eq(s.foot.y, TestLevelShape.GROUND - AncientTreeSites.FOOT_SINK, 0.001, "its foot sunk into the flat ground")
		assert_gt(at.length() - s.shape.reach, 2048.0, "%s past the view distance from the spawn" % placed["id"])
	assert_eq(kinds.size(), ContentRegistry.all("ancient_trees").size(), "every kind")
	var nearest := sites.nearest(Vector3.ZERO, 8000.0)
	assert_eq(nearest.def.id, &"great_oak", "the great oak is the nearest")
	assert_null(sites.site_of(Vector2i.ZERO), "no tree rolled from the seed")
	assert_eq(sites.by_id(nearest.id), nearest, "tptree finds it by id")


func test_open_ground_is_clear() -> void:
	var g := TestLevelShape.OPEN_GROUND
	var shape := TestLevelShape.new(TestLevelShape.SEED)
	for dx in range(-20, 21, 4):
		for dz in range(-20, 21, 4):
			var x := g.x + dx
			var z := g.y + dz
			assert_almost_eq(shape.height_at(x, z), TestLevelShape.GROUND, 0.001)
			assert_gt(TestLevelShape.blocks_sdf(x, TestLevelShape.GROUND + 1.0, z), 10.0)
	for p: Dictionary in TestLevelShape.PLANTS:
		assert_gt((p["at"] as Vector2).distance_to(g), 40.0, "%s off the open ground" % p["id"])
	assert_true(TestLevelShape.zone_at(g.x, g.y).is_empty())


func test_graph_matches_shape() -> void:
	var shape := TestLevelShape.new(TestLevelShape.SEED)
	var generator := TerrainGraphBuilder.build(shape)
	assert_not_null(generator)
	if generator == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var spots: Array[Vector3] = []
	for b: Dictionary in TestLevelShape.BLOCKS + TestLevelShape.RAMPS:
		var bc: Vector2 = b["centre"]
		spots.append(Vector3(bc.x + (b["half"] as Vector2).x, TestLevelShape.GROUND + 1.0, bc.y))
	for c in TestLevelShape.POOL_CENTRES:
		for i in 30:
			var a := rng.randf() * TAU
			var r := rng.randf_range(0.0, 62.0)
			var p := c + Vector2(cos(a), sin(a)) * r
			spots.append(Vector3(p.x, TestLevelShape.pool_height(r), p.y))
	var compared := 0
	var worst := 0.0
	for spot in spots:
		var origin := Vector3i(spot.floor()) - Vector3i.ONE * (SIZE / 2)
		var buffer := VoxelBuffer.new()
		buffer.create(SIZE, SIZE, SIZE)
		buffer.set_channel_depth(VoxelBuffer.CHANNEL_SDF, VoxelBuffer.DEPTH_32_BIT)
		generator.generate_block(buffer, origin, 0)
		for i in 24:
			var p := Vector3i(rng.randi_range(0, SIZE - 1), rng.randi_range(0, SIZE - 1), rng.randi_range(0, SIZE - 1))
			var got := buffer.get_voxel_f(p.x, p.y, p.z, VoxelBuffer.CHANNEL_SDF)
			var w := origin + p
			var want := shape.sdf_at(w.x, w.y, w.z)
			if absf(want) < 4.0 and absf(got) < 99.0:
				compared += 1
				worst = maxf(worst, absf(got - want))
	gut.p("compared %d voxels, worst difference %.4f" % [compared, worst])
	assert_gt(compared, 300)
	assert_lt(worst, 0.05, "graph and TestLevelShape agree")

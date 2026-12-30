extends GutTest


func _def(id: StringName, priority: int) -> BiomeDef:
	var d := BiomeDef.new()
	d.id = id
	d.priority = priority
	return d


func test_first_match_in_priority_order_wins() -> void:
	var hot := _def(&"hot", 10)
	hot.temperature_min = 0.5
	var low := _def(&"low", 20)
	low.height_max = 5.0
	var rest := _def(&"rest", 100)
	var set := BiomeSet.new([rest, low, hot])
	assert_eq(set.classify(0.0, 0.9, 0.0, 0.0).id, &"hot", "both hot and low match; hot has priority")
	assert_eq(set.classify(0.0, 0.0, 0.0, 0.0).id, &"low")
	assert_eq(set.classify(50.0, 0.0, 0.0, 0.0).id, &"rest")


func test_falls_back_to_last_biome_when_nothing_matches() -> void:
	var a := _def(&"a", 1)
	a.volcanic_min = 0.9
	var b := _def(&"b", 2)
	b.moisture_min = 0.9
	var set := BiomeSet.new([a, b])
	assert_eq(set.classify(0.0, 0.0, 0.0, 0.0).id, &"b")
	assert_null(BiomeSet.new().classify(0.0, 0.0, 0.0, 0.0))


func test_content_biomes_load() -> void:
	var set := BiomeSet.load_content()
	var ids := []
	for def in set.all():
		ids.append(String(def.id))
	ids.sort()
	assert_eq(ids, ["coast", "desert", "forest", "plains", "redwood", "snow", "swamp", "volcanic"])
	assert_eq(set.all()[-1].id, &"plains", "plains is the fallback")


func test_every_biome_occurs_in_a_generated_world() -> void:
	var set := BiomeSet.load_content()
	for world_seed: int in [1, 2]:
		var shape := TerrainShape.new(world_seed)
		var counts := {}
		var total := 0
		for ix in range(-60, 60):
			for iz in range(-60, 60):
				var id := set.biome_at(shape, ix * 200.0, iz * 200.0).id
				counts[id] = counts.get(id, 0) + 1
				total += 1
		var report := PackedStringArray()
		for def in set.all():
			var share: float = 100.0 * counts.get(def.id, 0) / total
			report.append("%s %.1f%%" % [def.id, share])
			assert_gt(share, 0.5, "seed %d: %s should cover some of a 24 km square" % [world_seed, def.id])
		gut.p("seed %d: %s" % [world_seed, ", ".join(report)])


func test_find_returns_a_place_in_that_biome() -> void:
	var set := BiomeSet.load_content()
	var shape := TerrainShape.new(1)
	var spot := set.find(shape, &"forest", Vector2.ZERO)
	assert_ne(spot, Vector2.INF)
	assert_eq(set.biome_at(shape, spot.x, spot.y).id, &"forest")


func test_redwoods_grow_only_where_forest_was() -> void:
	# Redwoods were added without a new GENERATOR_VERSION, so old saves still
	# load: castles, farms, lairs, nests and ancient trees must stay where they
	# were. That holds while redwood land is cut out of the forest alone and
	# everything that asks for a biome treats the two the same.
	var with := BiomeSet.load_content()
	var defs: Array[BiomeDef] = []
	for def in with.all():
		if def.id != &"redwood":
			defs.append(def)
	var without := BiomeSet.new(defs)
	var wrong := 0
	var redwood := 0
	for world_seed: int in [1, 2]:
		var shape := TerrainShape.new(world_seed)
		for ix in range(-60, 60):
			for iz in range(-60, 60):
				var now := with.biome_at(shape, ix * 200.0, iz * 200.0).id
				var before := without.biome_at(shape, ix * 200.0, iz * 200.0).id
				if now == &"redwood":
					redwood += 1
				if before != (&"forest" if now == &"redwood" else now):
					wrong += 1
	assert_gt(redwood, 100, "there are redwoods to look at")
	assert_eq(wrong, 0, "nothing but forest turned into redwoods")
	for kind: String in ["castles", "farms"]:
		for def: Resource in ContentRegistry.all(kind):
			assert_eq(def.biome_weights.get(&"redwood"), def.biome_weights.get(&"forest"), "%s: as in the forest" % def.id)
	for def: DragonDef in ContentRegistry.all("dragons"):
		assert_eq(def.home_biomes.has(&"redwood"), def.home_biomes.has(&"forest"), "%s: at home as in the forest" % def.id)
	var forest := with.get_by_id(&"forest")
	var woods := with.get_by_id(&"redwood")
	assert_eq(woods.ancient_tree_chance, forest.ancient_tree_chance, "ancient trees in the same places")
	# A saved nest in a crown must still lie on its floor.
	var a := AncientTreeShape.new(ContentRegistry.get_def("ancient_trees", forest.ancient_tree))
	var b := AncientTreeShape.new(ContentRegistry.get_def("ancient_trees", woods.ancient_tree))
	assert_eq(str(a.parts), str(b.parts), "the same body, in another bark")

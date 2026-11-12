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
	assert_eq(ids, ["coast", "desert", "forest", "plains", "snow", "swamp", "volcanic"])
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

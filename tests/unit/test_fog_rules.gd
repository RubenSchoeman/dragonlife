extends GutTest
## FogRules (docs/design/forest_fog.md): where and when fog hangs in the
## woods, and the gap a wing gust blows in it.


func _weather() -> WeatherState:
	return WeatherState.new(1, ContentRegistry.all("weather"))


func test_only_thick_woods_have_fog() -> void:
	var biomes := BiomeSet.load_content()
	var flora := FloraSet.load_content(biomes)
	for biome in biomes.all():
		var w := FogRules.woods(FogRules.trees_per_hectare(biome, flora))
		if biome.id in [&"forest", &"redwood", &"swamp"]:
			assert_gt(w, 0.95, "%s is woods" % biome.id)
		else:
			assert_eq(w, 0.0, "%s is not" % biome.id)


func test_all_three_are_needed() -> void:
	assert_almost_eq(FogRules.amount(-1.0, 1.0, 0.0), 1.0, 0.001, "damp midnight")
	assert_eq(FogRules.amount(1.0, 1.0, 0.0), 0.0, "noon")
	assert_eq(FogRules.amount(-0.1, 1.0, 0.0), 0.0, "never before WorldClock calls it night")
	assert_eq(FogRules.amount(-1.0, 0.0, 0.0), 0.0, "dry")
	assert_eq(FogRules.amount(-1.0, 1.0, 1.0), 0.0, "while it still rains")


func test_damp_follows_the_rain() -> void:
	var w := _weather()
	var day := 100.0 * w.day_length
	w.set_override(&"clear", day, INF, 0.0)
	assert_eq(FogRules.damp(w, day + w.hours(20.0)), 0.0, "a dry day")
	w.set_override(&"rain", day + w.hours(20.0), 2.0, 0.0)
	var end := day + w.hours(22.0)
	assert_almost_eq(FogRules.damp(w, end), 1.0, 0.001, "as it stops")
	assert_almost_eq(FogRules.damp(w, end + w.hours(4.0)), 1.0, 0.001, "hours later")
	# After an override the weather is the seed's own: look only at the rain's share.
	assert_eq(FogRules.damp_left(FogRules.DAMP_HOURS), 0.0, "dry again")
	assert_between(FogRules.damp_left(9.5), 0.4, 0.6, "drying")


func test_the_gap_opens_holds_and_closes() -> void:
	assert_eq(FogRules.gust_clear(0.0), 0.0)
	assert_almost_eq(FogRules.gust_clear(FogRules.GUST_OPEN + 1.0), 1.0, 0.001)
	assert_eq(FogRules.gust_clear(FogRules.gust_seconds()), 0.0)
	assert_almost_eq(FogRules.gust_front(FogRules.GUST_OPEN), 1.0, 0.001)
	assert_lt(FogRules.gust_front(0.1), 0.6)


func test_the_gap_runs_from_behind_the_dragon_ahead() -> void:
	var chest := Vector3(10.0, 5.0, 10.0)
	var gap := FogRules.gust_gap(chest, GustRules.axis(0.0, false), 9.0)
	var start: Vector3 = gap[0]
	var end: Vector3 = start + (gap[1] as Vector3) * float(gap[2])
	assert_gt(start.z, chest.z, "starts behind (it faces -z)")
	assert_almost_eq(chest.distance_to(end), 9.0 * FogRules.GUST_REACH, 0.01)
	assert_gt(end.y, chest.y - 4.0, "and hardly goes down")


func test_world_map_holds_the_woods() -> void:
	var biomes := BiomeSet.load_content()
	var shape := TerrainShape.new(1)
	var at := biomes.find(shape, &"redwood", Vector2.ZERO)
	var data := WorldMap.build_data(shape, biomes, at, [], {&"redwood": 1.0})
	var info: PackedFloat32Array = data["info"]
	var found := 0
	var wrong := 0
	var origin := at - Vector2.ONE * (WorldMap.SIZE * WorldMap.TEXEL * 0.5)
	for k in range(0, WorldMap.SIZE * WorldMap.SIZE, 37):
		var p := origin + (Vector2(k % WorldMap.SIZE, k / WorldMap.SIZE) + Vector2(0.5, 0.5)) * WorldMap.TEXEL
		var is_red := biomes.biome_at(shape, p.x, p.y).id == &"redwood"
		found += 1 if is_red else 0
		wrong += 1 if is_red != (info[k * 4] > 0.5) else 0
	assert_gt(found, 0)
	assert_eq(wrong, 0)

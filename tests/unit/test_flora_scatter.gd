extends GutTest

var shape: TerrainShape
var biomes: BiomeSet
var flora: FloraSet


func before_all() -> void:
	shape = TerrainShape.new(1)
	biomes = BiomeSet.load_content()
	flora = FloraSet.load_content(biomes)


func _forest_cell() -> Vector2i:
	var spot := biomes.find(shape, &"forest", Vector2(300.0, 300.0))
	return FloraScatter.cell_of(spot.x, spot.y)


func test_content_flora_loads_and_every_biome_entry_exists() -> void:
	assert_gt(flora.all().size(), 8)
	for biome in biomes.all():
		assert_false(biome.flora.is_empty(), "%s should have flora" % biome.id)
		for id: StringName in biome.flora:
			assert_not_null(flora.get_by_id(id), "%s lists unknown flora %s" % [biome.id, id])
	assert_gt(flora.tier(true).size(), 0, "there should be far types (trees)")
	assert_gt(flora.tier(false).size(), 0, "there should be near types")


func test_same_cell_gives_same_plants() -> void:
	var cell := _forest_cell()
	var a := FloraScatter.scatter(shape, biomes, flora, flora.all(), cell)
	var b := FloraScatter.scatter(TerrainShape.new(1), BiomeSet.load_content(), flora, flora.all(), cell)
	assert_false(a.is_empty(), "a forest cell should have plants")
	assert_eq(a, b)
	var other := FloraScatter.scatter(TerrainShape.new(2), biomes, flora, flora.all(), cell)
	assert_ne(a, other, "another seed gives other plants")


func test_one_type_does_not_depend_on_the_others() -> void:
	var cell := _forest_cell()
	var everything := FloraScatter.scatter(shape, biomes, flora, flora.all(), cell)
	var pine: Array[FloraDef] = [flora.get_by_id(&"pine")]
	var only := FloraScatter.scatter(shape, biomes, flora, pine, cell)
	assert_eq(only.get(&"pine"), everything.get(&"pine"))


func test_plants_stand_on_the_ground_inside_their_cell_and_out_of_deep_water() -> void:
	var checked := 0
	for cx in range(-12, 12):
		for cz in range(-12, 12):
			var cell := Vector2i(cx * 3, cz * 3)
			var plants := FloraScatter.scatter(shape, biomes, flora, flora.all(), cell)
			for id: StringName in plants:
				var def := flora.get_by_id(id)
				var data: PackedFloat32Array = plants[id]
				assert_eq(data.size() % FloraScatter.STRIDE, 0)
				for i in range(0, data.size(), FloraScatter.STRIDE):
					var x := data[i]
					var z := data[i + 2]
					var h := shape.height_at(x, z)
					checked += 1
					if FloraScatter.cell_of(x, z) != cell and absf(x - roundf(x / 64.0) * 64.0) > 0.01 and absf(z - roundf(z / 64.0) * 64.0) > 0.01:
						fail_test("%s at %.1f, %.1f is outside cell %s" % [id, x, z, cell])
					if absf(data[i + 1] - (h - def.sink * data[i + 4])) > 0.05:
						fail_test("%s is not on the ground" % id)
					if h < -def.max_water_depth - 0.05:
						fail_test("%s stands in water %.2f m deep" % [id, -h])
					if data[i + 4] < def.scale_min - 0.001 or data[i + 4] > def.scale_max + 0.001:
						fail_test("%s has scale %.2f" % [id, data[i + 4]])
	gut.p("checked %d plants" % checked)
	assert_gt(checked, 500)


func test_forest_density_is_close_to_the_biome_setting() -> void:
	var forest := biomes.get_by_id(&"forest")
	var want_per_ha: float = forest.flora[&"pine"]
	var pine: Array[FloraDef] = [flora.get_by_id(&"pine")]
	var found := 0
	var forest_cells := 0
	for cx in range(-40, 40):
		for cz in range(-40, 40):
			# Count only cells whose corners and centre are all forest.
			var all_forest := true
			for o: Vector2 in [Vector2(1, 1), Vector2(63, 1), Vector2(1, 63), Vector2(63, 63), Vector2(32, 32)]:
				if biomes.biome_at(shape, cx * 64.0 + o.x, cz * 64.0 + o.y) != forest:
					all_forest = false
			if not all_forest:
				continue
			forest_cells += 1
			var plants := FloraScatter.scatter(shape, biomes, flora, pine, Vector2i(cx, cz))
			if plants.has(&"pine"):
				found += plants[&"pine"].size() / FloraScatter.STRIDE
	assert_gt(forest_cells, 20)
	var per_ha := found / (forest_cells * 0.4096)
	gut.p("pines per hectare in forest: %.1f (setting %.1f, %d cells)" % [per_ha, want_per_ha, forest_cells])
	# Slopes and cave mouths remove some, so allow a wide band below the setting.
	assert_between(per_ha, want_per_ha * 0.5, want_per_ha * 1.1)

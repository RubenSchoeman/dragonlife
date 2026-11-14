extends GutTest
## Edible plants: PlantHarvest (eating and regrowth) and FloraFinder
## (finding the plant at a mouth from the deterministic scatter).


func _bush() -> FloraDef:
	var def := FloraDef.new()
	def.id = &"test_bush"
	def.food = &"berries"
	def.servings = 3.0
	def.regrow_seconds = 300.0
	return def


func test_untouched_plant_is_full() -> void:
	var h := PlantHarvest.new()
	assert_eq(h.left("a", _bush(), 0.0), 3.0)
	assert_eq(h.eaten_count(), 0)


func test_take_eats_up_to_what_is_left() -> void:
	var h := PlantHarvest.new()
	var def := _bush()
	assert_almost_eq(h.take("a", def, 1.0, 10.0), 1.0, 0.0001)
	assert_almost_eq(h.left("a", def, 10.0), 2.0, 0.0001)
	assert_almost_eq(h.take("a", def, 5.0, 10.0), 2.0, 0.0001, "only what is left")
	assert_almost_eq(h.left("a", def, 10.0), 0.0, 0.0001)
	assert_eq(h.take("a", def, 1.0, 10.0), 0.0, "a bare plant gives nothing")
	assert_false(h.can_eat("a", def, 10.0 + 10.0), "a little regrowth is still bare")
	assert_true(h.can_eat("a", def, 10.0 + 30.0), "a quarter serving back can be eaten")
	assert_almost_eq(h.left("b", def, 10.0), 3.0, 0.0001, "other plants are untouched")


func test_regrows_linearly_then_is_forgotten() -> void:
	var h := PlantHarvest.new()
	var def := _bush()
	h.take("a", def, 3.0, 0.0)
	assert_almost_eq(h.left("a", def, 150.0), 1.5, 0.0001, "half way after half the regrow time")
	assert_almost_eq(h.left("a", def, 400.0), 3.0, 0.0001)
	assert_eq(h.eaten_count(), 0, "full plants are dropped from the record")


func test_finds_edible_plant_at_its_base() -> void:
	var shape := TerrainShape.new(1)
	var biomes := BiomeSet.load_content()
	var flora := FloraSet.load_content(biomes)
	var plants := FloraFinder.edible(shape, biomes, flora)
	assert_false(plants.is_empty(), "shipped content has edible flora")
	# Find any berry bush near the forest.
	var forest := biomes.find(shape, &"forest", Vector2.ZERO)
	var found := {}
	for dx in range(-4, 5):
		var cell := FloraScatter.cell_of(forest.x, forest.y) + Vector2i(dx, 0)
		var all := FloraScatter.scatter(shape, biomes, flora, [flora.get_by_id(&"berry_bush")], cell)
		if all.has(&"berry_bush"):
			var a: PackedFloat32Array = all[&"berry_bush"]
			found = {"pos": Vector3(a[0], a[1], a[2]), "cell": cell}
			break
	assert_false(found.is_empty(), "a berry bush near the forest")
	if found.is_empty():
		return
	var base: Vector3 = found["pos"]
	var hit := plants.nearest(base + Vector3(1.0, 0.5, 0.0), 2.5)
	assert_false(hit.is_empty(), "the bush is in reach")
	assert_eq((hit["def"] as FloraDef).id, &"berry_bush")
	assert_eq(hit["key"], PlantHarvest.key(found["cell"], &"berry_bush", 0))
	assert_true(plants.nearest(base + Vector3(0.0, 10.0, 0.0), 2.5).is_empty(), "not from far above")


func test_dug_away_plant_is_gone() -> void:
	var shape := TerrainShape.new(1)
	var biomes := BiomeSet.load_content()
	var flora := FloraSet.load_content(biomes)
	var log := EditLog.new()
	var plants := FloraFinder.edible(shape, biomes, flora, log)
	var forest := biomes.find(shape, &"forest", Vector2.ZERO)
	var hit := {}
	for i in 40:
		hit = plants.nearest(Vector3(forest.x + i * 8.0, shape.height_at(forest.x + i * 8.0, forest.y), forest.y), 6.0)
		if not hit.is_empty():
			break
	assert_false(hit.is_empty(), "some edible plant near the forest")
	if hit.is_empty():
		return
	var base: Vector3 = hit["position"]
	log.add(DigOp.remove_sphere(base, 3.0))
	var again := plants.nearest(base, 1.0)
	assert_true(again.is_empty() or again["key"] != hit["key"], "a dug-away plant cannot be eaten")


func test_food_item_record_round_trip() -> void:
	var item := FoodItem.new(7, FoodDef.load_by_id(&"meat"), Vector3(1, 2, 3), 0.25)
	item.portions = 2.5
	item.carried_by = 4
	var copy := FoodItem.from_record(item.to_record())
	assert_eq(copy.id, 7)
	assert_eq(copy.def.id, &"meat")
	assert_eq(copy.position, Vector3(1, 2, 3))
	assert_almost_eq(copy.left, 0.25, 0.0001)
	assert_almost_eq(copy.portions, 2.5, 0.0001)
	assert_eq(copy.carried_by, 4)
	assert_almost_eq(item.total_food(), FoodDef.load_by_id(&"meat").food * 2.5, 0.001)
	assert_null(FoodItem.from_record([1, "rocks", Vector3.ZERO, 1.0, 1.0, "", 1.0, 0]))


func test_entities_migration_adds_item_fields() -> void:
	var r := SaveMigrations.upgrade("entities", {"format": 1, "entities": [{"kind": "food", "food": "meat", "position": [0, 0, 0], "left": 1.0}]})
	var e: Dictionary = r["data"]["entities"][0]
	assert_eq(r["data"]["format"], SaveMigrations.current("entities"))
	assert_eq(e["portions"], 1.0)
	assert_eq(e["fauna"], "")
	var item := FoodItem.from_dict(e)
	assert_not_null(item)
	assert_eq(item.portions, 1.0)


func test_corpse_rots_at_its_time() -> void:
	var item := FoodItem.new(1, FoodDef.load_by_id(&"meat"), Vector3.ZERO)
	assert_false(item.is_rotten(1e9), "rot_at 0 never rots")
	item.rot_at = 100.0
	assert_false(item.is_rotten(99.9))
	assert_true(item.is_rotten(100.0))


func test_corpse_drawn_at_animal_size_and_shrinks() -> void:
	var item := FoodItem.new(1, FoodDef.load_by_id(&"meat"), Vector3.ZERO)
	item.fauna = &"deer"
	item.scale = 1.2
	item.portions = 6.0
	assert_almost_eq(FoodItems.draw_scale(item), 1.2, 0.001, "a whole corpse is its animal's size")
	item.left = 0.125
	assert_almost_eq(FoodItems.draw_scale(item), 0.6, 0.001, "an eighth left is half as big")
	item.left = 0.0
	assert_gt(FoodItems.draw_scale(item), 0.3, "never shrinks to nothing on screen")
	var lump := FoodItem.new(2, FoodDef.load_by_id(&"meat"), Vector3.ZERO)
	lump.portions = 8.0
	assert_almost_eq(FoodItems.draw_scale(lump), 2.0, 0.001, "a lump grows with its portions")

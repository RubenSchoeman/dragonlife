extends GutTest
## Nest materials and comfort (Phase 10 task 2): plain things (ThingDef) on
## the item record, knocked off plants (ThingHarvest), NestRules.comfort
## and the quality it scales, BuiltNest.take, the species' wishes and the
## nest's look. See docs/design/nesting.md "Materials and comfort".


func _def(materials: Dictionary) -> NestDef:
	var d := NestDef.new()
	d.id = &"test"
	d.materials = materials
	return d


func test_comfort_is_the_share_of_wanted_pieces_present() -> void:
	var def := _def({&"stick": 4, &"horn": 2})
	assert_eq(NestRules.comfort(def, {}), 0.0)
	assert_almost_eq(NestRules.comfort(def, {"stick": 3}), 0.5, 0.001)
	assert_almost_eq(NestRules.comfort(def, {"stick": 4, "horn": 1}), 5.0 / 6.0, 0.001)
	assert_eq(NestRules.comfort(def, {"stick": 9, "horn": 2}), 1.0, "extra pieces do not count")
	assert_almost_eq(NestRules.comfort(def, {"stick": 9}), 4.0 / 6.0, 0.001, "nor make up for another kind")
	assert_eq(NestRules.comfort(def, {"scale": 5}), 0.0, "an unwanted material is no comfort")
	assert_eq(NestRules.comfort(_def({}), {}), 1.0, "a species that wants nothing is always comfortable")


func test_quality_is_the_place_scaled_by_comfort() -> void:
	assert_almost_eq(NestRules.nest_quality(0.8, 0.0), 0.4, 0.001)
	assert_almost_eq(NestRules.nest_quality(0.8, 0.5), 0.6, 0.001)
	assert_almost_eq(NestRules.nest_quality(0.8, 1.0), 0.8, 0.001)
	assert_almost_eq(NestRules.nest_quality(0.8, 3.0), 0.8, 0.001, "clamped")


func test_still_wanted_and_the_material_lines() -> void:
	var def := _def({&"stick": 4, &"dry_grass": 2})
	assert_eq(NestRules.still_wanted(def, {"stick": 1}, &"stick"), 3)
	assert_eq(NestRules.still_wanted(def, {"stick": 5}, &"stick"), 0)
	assert_eq(NestRules.still_wanted(def, {}, &"horn"), 0)
	assert_eq(NestRules.describe_materials(def, {"stick": 1, "dry_grass": 7}), PackedStringArray(["Dry grass 2 / 2", "Stick 1 / 4"]))
	assert_eq(NestRules.material_name(&"horn"), "Horn")


func test_inside_the_ring() -> void:
	var at := Vector3(10.0, 5.0, 10.0)
	assert_true(NestRules.inside_ring(at, at + Vector3(2.0, 0.5, 2.0)))
	assert_false(NestRules.inside_ring(at, at + Vector3(3.0, 0.0, 3.0)), "outside the sticks")
	assert_false(NestRules.inside_ring(at, at + Vector3(0.0, 4.0, 0.0)), "on the land above a burrow")


func test_a_built_nest_takes_what_its_species_wants() -> void:
	var n := BuiltNest.new()
	n.id = 3
	n.species = &"earth"
	n.quality = 0.8
	var want := int(NestDef.of(&"earth").materials[&"claw"])
	for i in want:
		assert_true(n.take(&"claw"))
	assert_false(n.take(&"claw"), "no more than it wants")
	assert_false(n.take(&"horn"), "an earth nest wants no horns")
	assert_eq(int(n.materials["claw"]), want)
	assert_gt(n.comfort(), 0.0)
	assert_lt(n.worth(), n.quality)
	var copy := BuiltNest.from_dict(JSON.parse_string(JSON.stringify(n.to_dict())))
	assert_eq(int(copy.materials["claw"]), want, "materials are saved")
	assert_almost_eq(copy.comfort(), n.comfort(), 0.001)
	assert_eq(BuiltNest.from_record(n.to_record()).materials, n.materials, "and sent")


func test_every_species_wants_materials_found_in_its_land() -> void:
	for species: DragonDef in ContentRegistry.all("dragons"):
		var def := NestDef.of(species.id)
		assert_not_null(def, String(species.id))
		assert_false(def.materials.is_empty(), "%s wants materials" % species.id)
		var biomes := NestRules.wanted_biomes(def, species)
		for id: Variant in def.materials:
			var m := StringName(str(id))
			if PartDef.exists(m):
				continue  # dragon parts come from dead dragons, anywhere
			assert_true(ThingDef.exists(m), "%s: %s is a part or a thing" % [species.id, m])
			var found := false
			for biome_id in biomes:
				var biome: BiomeDef = ContentRegistry.get_def("biomes", biome_id)
				for flora_id: Variant in biome.flora:
					var flora: FloraDef = ContentRegistry.get_def("flora", StringName(flora_id))
					if flora.gives == m:
						found = true
			assert_true(found, "%s: some plant of its nesting land gives %s" % [species.id, m])
	assert_true(ContentRegistry.problems().is_empty(), "\n".join(ContentRegistry.problems()))


func test_a_thing_is_not_food_and_is_saved_and_sent() -> void:
	var item := FoodItem.new(5, null, Vector3(1.0, 2.0, 3.0))
	item.thing = &"stick"
	item.yaw = 0.5
	assert_true(item.is_thing())
	assert_false(item.is_food())
	assert_false(item.is_part())
	assert_false(item.is_corpse())
	assert_eq(item.material(), &"stick")
	assert_eq(item.label(), "stick")
	assert_almost_eq(item.mass(), ThingDef.load_by_id(&"stick").mass, 0.001)
	assert_eq(item.total_food(), 0.0)
	var saved := FoodItem.from_dict(JSON.parse_string(JSON.stringify(item.to_dict())))
	assert_eq(saved.thing, &"stick")
	assert_true(saved.position.is_equal_approx(item.position))
	assert_almost_eq(saved.yaw, 0.5, 0.001)
	var sent := FoodItem.from_record(item.to_record())
	assert_eq(sent.thing, &"stick")
	assert_eq(sent.id, 5)
	assert_null(FoodItem.from_dict({"kind": "thing", "thing": "nothing", "position": [0, 0, 0]}))
	var meat := FoodItem.new(1, FoodDef.load_by_id(&"meat"), Vector3.ZERO)
	assert_eq(meat.material(), &"", "food is no material")


func test_only_food_is_found_for_eating() -> void:
	var items := FoodItems.new()
	var grass := FoodItem.new(1, null, Vector3.ZERO)
	grass.thing = &"dry_grass"
	items.items[1] = grass
	assert_null(items.nearest(Vector3.ZERO, 3.0, FoodItems.FOOD))
	assert_eq(items.nearest(Vector3.ZERO, 3.0, FoodItems.PARTS), grass)
	items.free()


func test_a_plant_gives_its_things_and_grows_them_back() -> void:
	var g := ThingHarvest.new()
	var tree := ContentRegistry.get_def("flora", &"dead_tree") as FloraDef
	assert_eq(tree.gives, &"stick")
	for i in int(tree.gives_count):
		assert_true(g.give("k", tree, 0.0), "stick %d" % i)
	assert_false(g.give("k", tree, 1.0), "bare")
	assert_true(g.give("k", tree, tree.gives_regrow_seconds / tree.gives_count + 1.0), "one grew back")
	var rock := ContentRegistry.get_def("flora", &"boulder") as FloraDef
	assert_false(g.can_give("r", rock, 0.0), "a rock gives nothing")
	var eaten := PlantHarvest.new()
	var bush := ContentRegistry.get_def("flora", &"berry_bush") as FloraDef
	assert_eq(eaten.left("b", bush, 0.0), bush.servings, "food on plants is counted as before")


func test_the_nest_shows_what_it_holds() -> void:
	var earth := DragonDef.load_by_id(&"earth")
	var bare := NestModel.build_mesh(earth, Vector3.ZERO)
	var full := NestModel.build_mesh(earth, Vector3.ZERO, Callable(), {"dry_grass": 6, "stick": 4})
	assert_gt(full.surface_get_array_len(0), bare.surface_get_array_len(0), "grass and sticks add pieces")
	var model := NestModel.new(earth, Callable(), {"claw": 2, "horn": 1, "stick": 1})
	add_child_autofree(model)
	assert_eq(model.parts_drawn, 3, "parts are drawn as pieces")
	assert_eq(model.materials_hash, {"claw": 2, "horn": 1, "stick": 1}.hash())

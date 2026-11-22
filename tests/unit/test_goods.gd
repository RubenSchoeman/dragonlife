extends GutTest
## GoodDef: farm goods as data, and the registry's checks on them
## (docs/design/farms.md, "Phase 27", task 1).

const Registry := preload("res://src/core/content_registry.gd")


func test_shipped_goods() -> void:
	var ids := ContentRegistry.ids("goods")
	for want: String in ["milk", "eggs", "wool", "wheat", "barley", "cabbage", "carrot", "turnip", "beef", "pork", "mutton", "chicken_meat"]:
		assert_true(ids.has(want), "good %s" % want)
	for g: GoodDef in ContentRegistry.all("goods"):
		assert_eq(g.problems(), PackedStringArray(), String(g.id))
		if g.is_food():
			assert_not_null(FoodDef.load_by_id(g.food), "%s names a food" % g.id)
			assert_gt(g.value(), 0.0, "%s is filling" % g.id)
	var wool := GoodDef.by_id(&"wool")
	assert_false(wool.is_food(), "wool is not food")
	assert_eq(wool.value(), 0.0)
	assert_almost_eq(GoodDef.by_id(&"milk").value(), 12.0, 0.01, "a pail: 3 portions of 4")
	assert_gt(GoodDef.by_id(&"beef").value(), GoodDef.by_id(&"eggs").value(), "beef is more filling than eggs")


func test_crops_and_produce_name_goods() -> void:
	for c: CropDef in ContentRegistry.all("crops"):
		var g := GoodDef.by_id(c.yield_good)
		assert_not_null(g, "crop %s yields a good" % c.id)
		if g != null:
			# A harvest feeds about as much as the ripe field did.
			assert_almost_eq(g.portions * c.yield_amount, c.portions, 0.1, "crop %s" % c.id)
			assert_eq(g.food, c.food, "crop %s good is its food" % c.id)
	for a: FaunaDef in ContentRegistry.all("fauna"):
		if a.produce != &"":
			assert_true(GoodDef.exists(a.produce), "%s produce %s is a good" % [a.id, a.produce])


func test_registry_catches_a_bad_good() -> void:
	var r: Node = autofree(Registry.new())
	r.scan("res://tests/unit/content_fixture")
	var text := "\n".join(r.problems())
	assert_string_contains(text, "good sour_milk: weight must be over 0")
	assert_string_contains(text, "good sour_milk: unknown foods id 'caviar'")

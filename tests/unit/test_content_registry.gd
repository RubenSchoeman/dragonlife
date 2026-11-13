extends GutTest
## ContentRegistry: discovery by folder, lookups, and validation.

const Registry := preload("res://src/core/content_registry.gd")


func test_shipped_content_has_no_problems() -> void:
	var r: Node = autofree(Registry.new())
	r.scan()
	assert_eq(r.problems(), PackedStringArray(), "shipped content should be clean")
	for kind: String in ["biomes", "flora", "foods", "dragons"]:
		assert_gt(r.all(kind).size(), 0, "some %s" % kind)


func test_lookups() -> void:
	var r: Node = autofree(Registry.new())
	r.scan()
	var meat := r.get_def("foods", &"meat") as FoodDef
	assert_not_null(meat)
	assert_eq(meat.id, &"meat")
	assert_true(r.has("dragons", &"fire"))
	assert_false(r.has("foods", &"rocks"))
	assert_null(r.get_def("nonsense", &"meat"))
	var ids: PackedStringArray = r.ids("biomes")
	var sorted := ids.duplicate()
	sorted.sort()
	assert_eq(ids, sorted, "ids come sorted")


func test_broken_fixture_reports_each_problem() -> void:
	var r: Node = autofree(Registry.new())
	r.scan("res://tests/unit/content_fixture")
	var text := "\n".join(r.problems())
	assert_true(r.has("foods", &"good"), "a good file loads")
	assert_false(r.has("foods", &"other"), "an id that does not match its file is skipped")
	assert_string_contains(text, "misnamed.tres: id 'other' does not match")
	assert_string_contains(text, "wrong_type.tres: not a BiomeDef")
	assert_string_contains(text, "unknown behaviour 'dancer'")
	assert_string_contains(text, "unknown foods id 'steak'")
	assert_string_contains(text, "unknown biomes id 'nowhere'")
	assert_string_contains(text, "unknown fauna id 'unicorn'")
	assert_false(text.contains("'beast'"), "a known prey id is fine")


func test_autoload_is_the_shared_registry() -> void:
	assert_eq(FoodDef.load_by_id(&"meat"), ContentRegistry.get_def("foods", &"meat"))
	assert_eq(DragonDef.load_by_id(&"fire").id, &"fire")
	assert_eq(DragonDef.load_by_id(&"nope").id, &"nope", "unknown dragon types fall back to defaults")

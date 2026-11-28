extends GutTest
## LineageRules: a young takes one element from each parent and one
## parent's body. See docs/design/kin.md, "Lineage".


func test_two_pure_parents_of_one_kind_make_a_pure_young() -> void:
	var c := LineageRules.child(7, &"fire", [&"fire"], &"fire", [&"fire"])
	assert_eq(c["species"], &"fire")
	assert_eq(c["kin"], &"fire")
	assert_eq(c["elements"], [&"fire"] as Array[StringName])


func test_two_species_make_a_hybrid_with_one_body() -> void:
	var bodies := {}
	for seed in 60:
		var c := LineageRules.child(seed, &"fire", [&"fire"], &"water", [&"water"])
		assert_eq(c["elements"], [&"fire", &"water"] as Array[StringName], "always both elements, sorted")
		assert_true(c["species"] in [&"fire", &"water"])
		assert_ne(c["species"], c["kin"], "kin is the other parent")
		bodies[c["species"]] = true
	assert_eq(bodies.size(), 2, "either parent's body")


func test_a_hybrid_parent_passes_on_one_of_its_elements() -> void:
	var seen := {}
	for seed in 80:
		var c := LineageRules.child(seed, &"fire", [&"fire", &"water"], &"water", [&"water"])
		seen[str(c["elements"])] = true
	assert_eq(seen.size(), 2, "pure water or fire+water")


func test_the_same_seed_gives_the_same_young() -> void:
	var a := LineageRules.child(42, &"ice", [&"ice"], &"earth", [&"earth"])
	var b := LineageRules.child(42, &"ice", [&"ice"], &"earth", [&"earth"])
	assert_eq(a, b)


func test_combine_and_read() -> void:
	assert_eq(LineageRules.combine(&"water", &"fire"), [&"fire", &"water"] as Array[StringName])
	assert_eq(LineageRules.combine(&"ice", &"ice"), [&"ice"] as Array[StringName])
	assert_eq(LineageRules.read(null, &"earth"), [&"earth"] as Array[StringName], "missing: the fallback")
	assert_eq(LineageRules.read(["fire", "ice"], &"earth"), [&"fire", &"ice"] as Array[StringName])
	assert_eq(LineageRules.write([&"fire", &"ice"] as Array[StringName]), ["fire", "ice"])

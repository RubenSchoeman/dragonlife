extends GutTest
## HybridRules and the hybrids in content: every pair of the four elements
## has one hybrid; its ability replaces the body's; its colours lean to its
## tint. See docs/design/kin.md.


func test_every_pair_of_elements_has_a_hybrid() -> void:
	var elements: Array[StringName] = []
	# Two species may share an element (the splinter dragon is of earth).
	for d: DragonDef in ContentRegistry.all("dragons"):
		if not elements.has(d.element_id()):
			elements.append(d.element_id())
	assert_eq(elements.size(), 4)
	assert_eq(DragonDef.load_by_id(&"splinter").element_id(), &"earth")
	assert_eq(HybridRules.species_of(&"earth").id, &"earth", "an element's own species comes first")
	for i in elements.size():
		for j in range(i + 1, elements.size()):
			var h := HybridRules.find(LineageRules.combine(elements[i], elements[j]))
			assert_not_null(h, "%s + %s has a hybrid" % [elements[i], elements[j]])
			if h != null:
				assert_true(AbilityDef.load_by_id(h.ability) != null, "%s's ability exists" % h.id)


func test_the_owner_s_pairs() -> void:
	var want := {"fire+water": &"steam", "earth+fire": &"magma", "fire+ice": &"lightning",
			"ice+water": &"hail", "earth+water": &"mud", "earth+ice": &"crystal"}
	for key: String in want:
		var parts := key.split("+")
		var h := HybridRules.find(LineageRules.combine(StringName(parts[0]), StringName(parts[1])))
		assert_eq(h.id if h != null else &"", want[key], key)


func test_ability_of_pure_and_hybrid() -> void:
	var fire := DragonDef.load_by_id(&"fire")
	assert_eq(HybridRules.ability_id(fire, [&"fire"] as Array[StringName]), &"fire_breath", "pure: its species'")
	assert_eq(HybridRules.ability_id(fire, [&"fire", &"water"] as Array[StringName]), &"steam_breath", "hybrid: the hybrid's")
	var none: Array = []
	assert_eq(HybridRules.ability_id(fire, [&"fire", &"water"] as Array[StringName], none), &"fire_breath", "no such hybrid: its species'")


func test_a_hybrid_dragon_uses_its_ability_and_colours() -> void:
	var fire := DragonDef.load_by_id(&"fire")
	var water := DragonDef.load_by_id(&"water")
	var d := Dragon.new(fire)
	assert_eq(d.ability.id, &"fire_breath")
	assert_false(d.is_hybrid())
	d.set_kind(fire, [&"fire", &"water"] as Array[StringName])
	assert_true(d.is_hybrid())
	assert_eq(d.ability.id, &"steam_breath")
	assert_ne(d.def.color_body, fire.color_body, "the body leans to the tint")
	assert_eq(d.species, fire, "the body species stays")
	var h := HybridRules.find(d.elements)
	assert_eq(d.def.color_wing, water.color_wing.lerp(h.tint, h.tint_share), "wings from the other parent, tinted")
	d.set_kind(water, [&"water"] as Array[StringName])
	assert_eq(d.ability.id, &"water_jet", "a pure water dragon again")
	d.free()


func test_name_of() -> void:
	var fire := DragonDef.load_by_id(&"fire")
	assert_eq(HybridRules.name_of(fire, [&"fire"] as Array[StringName]), fire.display_name)
	assert_string_contains(HybridRules.name_of(fire, [&"fire", &"water"] as Array[StringName]), "Steam")

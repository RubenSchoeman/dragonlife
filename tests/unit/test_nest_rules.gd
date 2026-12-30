extends GutTest
## NestRules: a spot scored against a species' wishes (NestDef), the weakest
## point decides, and the four species' files. See docs/design/nesting.md.


func _survey(biome: StringName, temperature: float, enclosure: float, depth: float, water: float) -> NestSurvey:
	var s := NestSurvey.new()
	s.biome = biome
	s.temperature = temperature
	s.enclosure = enclosure
	s.depth = depth
	s.water = water
	return s


func _species(home: Array[StringName]) -> DragonDef:
	var d := DragonDef.new()
	d.id = &"test"
	d.home_biomes = home
	return d


func _score(lines: Array[Dictionary], line_name: String) -> float:
	for line in lines:
		if line["name"] == line_name:
			return line["score"]
	return -1.0


func test_range_score_falls_in_a_straight_line_outside_the_range() -> void:
	assert_eq(NestRules.range_score(0.5, 0.0, 1.0, 0.3), 1.0)
	assert_eq(NestRules.range_score(0.0, 0.0, 1.0, 0.3), 1.0, "the ends are inside")
	assert_almost_eq(NestRules.range_score(-0.15, 0.0, 1.0, 0.3), 0.5, 0.0001)
	assert_almost_eq(NestRules.range_score(1.1, 0.0, 1.0, 0.4), 0.75, 0.0001)
	assert_eq(NestRules.range_score(-0.3, 0.0, 1.0, 0.3), 0.0)
	assert_eq(NestRules.range_score(5.0, 0.0, 1.0, 0.3), 0.0)
	assert_eq(NestRules.range_score(INF, 0.0, 30.0, 15.0), 0.0, "no water at all")


func test_a_def_that_asks_for_nothing_is_content_anywhere() -> void:
	var def := NestDef.new()
	def.water_max = 100000.0
	def.flatness_max = 100.0
	var lines := NestRules.report(def, _species([]), _survey(&"desert", 0.9, 0.0, 0.0, INF))
	assert_eq(lines.size(), 0)
	assert_eq(NestRules.quality(lines), 1.0)
	assert_true(NestRules.is_buildable(lines))


func test_the_biome_is_all_or_nothing_and_defaults_to_the_home_biomes() -> void:
	var def := NestDef.new()
	var species := _species([&"forest", &"plains"])
	assert_eq(_score(NestRules.report(def, species, _survey(&"plains", 0.0, 0.0, 0.0, 10.0)), "Land"), 1.0)
	var wrong := NestRules.report(def, species, _survey(&"desert", 0.0, 0.0, 0.0, 10.0))
	assert_eq(_score(wrong, "Land"), 0.0)
	assert_false(NestRules.is_buildable(wrong))
	def.biomes = [&"desert"]
	assert_eq(_score(NestRules.report(def, species, _survey(&"desert", 0.0, 0.0, 0.0, 10.0)), "Land"), 1.0, "the def's own list wins")


func test_the_weakest_point_decides() -> void:
	var def := NestDef.new()
	def.enclosure_min = 0.6
	def.depth_min = 3.0
	def.water_max = 200.0
	var species := _species([&"forest"])
	var good := NestRules.report(def, species, _survey(&"forest", 0.0, 0.9, 6.0, 80.0))
	assert_eq(NestRules.quality(good), 1.0)
	# A little too open (0.45 of 0.6, margin 0.3: half), everything else fine.
	var open := NestRules.report(def, species, _survey(&"forest", 0.0, 0.45, 6.0, 80.0))
	assert_almost_eq(_score(open, "Shelter"), 0.5, 0.0001)
	assert_almost_eq(NestRules.quality(open), 0.5, 0.0001)
	assert_true(NestRules.is_buildable(open), "half is just enough")
	# On open ground: nothing of what it wants.
	var surface := NestRules.report(def, species, _survey(&"forest", 0.0, 0.1, 0.0, 80.0))
	assert_eq(NestRules.quality(surface), 0.0)
	assert_false(NestRules.is_buildable(surface))
	# Deep and closed but 1.5 m too shallow: half again.
	var shallow := NestRules.report(def, species, _survey(&"forest", 0.0, 0.9, 1.5, 80.0))
	assert_almost_eq(NestRules.quality(shallow), 0.5, 0.0001)
	# Water 250 m off where 200 m is wanted (margin 100 m): half.
	var dry := NestRules.report(def, species, _survey(&"forest", 0.0, 0.9, 6.0, 250.0))
	assert_almost_eq(_score(dry, "Water"), 0.5, 0.0001)


func test_the_report_says_what_is_wrong() -> void:
	var def := NestDef.new()
	def.enclosure_min = 0.6
	def.temperature_max = -0.2
	var lines := NestRules.report(def, _species([&"snow"]), _survey(&"plains", 0.3, 0.2, 0.0, INF))
	var text := "\n".join(NestRules.describe(lines))
	gut.p(text)
	assert_string_contains(text, "wants snow")
	assert_string_contains(text, "too warm")
	assert_string_contains(text, "too open (20 % enclosed, wants 60 %)")
	assert_string_contains(text, "none within")
	assert_string_contains(text, "Not good enough")
	var fine := NestRules.describe(NestRules.report(def, _species([&"snow"]), _survey(&"snow", -0.6, 0.8, 0.0, 40.0)))
	assert_string_contains(fine[fine.size() - 1], "Good enough to build")


func test_who_may_build() -> void:
	var adult := GrowthRules.by_id(&"adult")
	var juvenile := GrowthRules.by_id(&"juvenile")
	assert_eq(NestRules.builder_refusal(adult, false, true, false), "")
	assert_string_contains(NestRules.builder_refusal(juvenile, false, true, false), "Too young")
	assert_string_contains(NestRules.builder_refusal(adult, true, true, false), "dead")
	assert_string_contains(NestRules.builder_refusal(adult, false, false, false), "ground")
	assert_string_contains(NestRules.builder_refusal(adult, false, true, true), "carry")
	for stage in GrowthRules.stages():
		assert_eq(stage.can_nest, stage.id == &"adult", "only adults build (%s)" % stage.id)


func test_every_species_has_nest_wishes_that_tell_them_apart() -> void:
	var open_shore := _survey(&"coast", 0.2, 0.05, 0.0, 20.0)
	var hot_plain := _survey(&"desert", 0.5, 0.1, 0.0, 250.0)
	var snow_cleft := _survey(&"snow", -0.6, 0.6, 1.0, 150.0)
	var burrow := _survey(&"forest", 0.1, 0.9, 6.0, 100.0)
	var places := {&"water": open_shore, &"fire": hot_plain, &"ice": snow_cleft, &"earth": burrow}
	for id in ContentRegistry.ids(&"dragons"):
		var species := DragonDef.load_by_id(StringName(id))
		var def := NestDef.of(species.id)
		assert_not_null(def, "%s has a file in content/nests" % id)
		if def == null:
			continue
		for place_of: StringName in places:
			var q := NestRules.quality(NestRules.report(def, species, places[place_of]))
			if place_of == species.id:
				assert_eq(q, 1.0, "%s likes its own kind of place" % id)
			else:
				assert_lt(q, NestRules.MIN_QUALITY, "%s cannot build in a %s dragon's place" % [id, place_of])
	# An earth dragon on open forest ground, and an ice dragon on open snow, must make shelter.
	assert_false(NestRules.is_buildable(NestRules.report(NestDef.of(&"earth"), DragonDef.load_by_id(&"earth"), _survey(&"forest", 0.1, 0.1, 0.0, 100.0))))
	assert_false(NestRules.is_buildable(NestRules.report(NestDef.of(&"ice"), DragonDef.load_by_id(&"ice"), _survey(&"snow", -0.6, 0.05, 0.0, 100.0))))


## Phase 30: an ancient tree's crown shelters every kind: open and on the
## surface, the shelter and depth needs count as met; the rest still count.
func test_an_ancient_tree_crown_meets_every_shelter_need() -> void:
	for id: StringName in [&"earth", &"ice", &"fire", &"water"]:
		var def: NestDef = ContentRegistry.get_def("nests", id)
		var dragon := DragonDef.load_by_id(id)
		var s := _survey(dragon.home_biomes[0] if not dragon.home_biomes.is_empty() else &"forest", 0.0, 0.05, 0.0, 10.0)
		if def.temperature_min > -50.0 and def.temperature_max < 50.0:
			s.temperature = (def.temperature_min + def.temperature_max) * 0.5
		elif def.temperature_min > -50.0:
			s.temperature = def.temperature_min + 0.1
		elif def.temperature_max < 50.0:
			s.temperature = def.temperature_max - 0.1
		var open := NestRules.report(def, dragon, s)
		s.in_ancient_tree = true
		var up := NestRules.report(def, dragon, s)
		assert_eq(_score(up, "Depth"), -1.0, "%s: no depth line in a crown" % id)
		if def.enclosure_min > 0.0 or def.depth_min > 0.0 or def.depth_max < 10000.0:
			assert_eq(_score(up, "Shelter"), 1.0, "%s: sheltered in a crown" % id)
			var said := false
			for line in up:
				said = said or String(line["text"]) == NestRules.IN_TREE
			assert_true(said, "%s: says why" % id)
		assert_gte(NestRules.quality(up), NestRules.quality(open), "%s: never worse up there" % id)
		assert_true(NestRules.is_buildable(up), "%s: buildable in a crown near water" % id)


func test_the_crown_does_not_bring_water() -> void:
	var def: NestDef = ContentRegistry.get_def("nests", &"earth")
	var dragon := DragonDef.load_by_id(&"earth")
	var s := _survey(dragon.home_biomes[0], 0.0, 0.0, 0.0, INF)
	s.in_ancient_tree = true
	s.tree_biome = &"snow"
	assert_false(NestRules.is_buildable(NestRules.report(def, dragon, s)), "a tree of another land: no water, no nest")


func test_every_species_can_nest_in_its_own_lands_trees() -> void:
	# Owner request 2026-12-30: all dragons can nest in their biome's ancient
	# tree, whatever the land round it (no water near, cold highlands, the
	# crown over a biome edge).
	for species: DragonDef in ContentRegistry.all("dragons"):
		var def: NestDef = ContentRegistry.get_def("nests", species.id)
		for home: StringName in NestRules.wanted_biomes(def, species):
			var s := _survey(&"not_its_land", -5.0 if def.temperature_min > -50.0 else 5.0, 0.0, 0.0, INF)
			s.in_ancient_tree = true
			s.tree_biome = home
			var lines := NestRules.report(def, species, s)
			assert_true(NestRules.in_own_tree(def, species, s), "%s in a %s tree" % [species.id, home])
			assert_eq(NestRules.quality(lines), 1.0, "%s: a %s tree's crown is a home: %s" % [species.id, home, NestRules.describe(lines)])
			s.flatness = def.flatness_max + NestRules.FLATNESS_MARGIN
			assert_false(NestRules.is_buildable(NestRules.report(def, species, s)), "%s: flatness still counts" % species.id)


func test_a_tree_of_another_land_keeps_the_lands_needs() -> void:
	var def: NestDef = ContentRegistry.get_def("nests", &"fire")
	var dragon := DragonDef.load_by_id(&"fire")
	var s := _survey(&"snow", -0.8, 0.0, 0.0, INF)
	s.in_ancient_tree = true
	s.tree_biome = &"snow"
	assert_false(NestRules.in_own_tree(def, dragon, s))
	var lines := NestRules.report(def, dragon, s)
	assert_eq(_score(lines, "Land"), 0.0, "a fire dragon in a giant fir: wrong land")
	assert_eq(_score(lines, "Warmth"), 0.0, "and too cold")


func test_flatness_line() -> void:
	var def := NestDef.new()
	def.water_max = 100000.0
	var s := _survey(&"plains", 0.0, 0.0, 0.0, 10.0)
	s.flatness = 0.4
	var lines := NestRules.report(def, _species([]), s)
	assert_eq(_score(lines, "Flatness"), 1.0)
	assert_string_contains("\n".join(NestRules.describe(lines)), "Flatness: flat")
	s.flatness = 1.2
	lines = NestRules.report(def, _species([]), s)
	assert_eq(_score(lines, "Flatness"), 1.0, "under flatness_max (1.5)")
	assert_string_contains("\n".join(NestRules.describe(lines)), "a little uneven")
	s.flatness = 2.0
	lines = NestRules.report(def, _species([]), s)
	assert_almost_eq(_score(lines, "Flatness"), 0.5, 0.001, "half a metre over, of a metre's margin")
	s.flatness = 2.6
	lines = NestRules.report(def, _species([]), s)
	var text := "\n".join(NestRules.describe(lines))
	assert_false(NestRules.is_buildable(lines), "too uneven to build")
	assert_string_contains(text, "too uneven")
	assert_string_contains(text, "sweep it with your tail [Z]")

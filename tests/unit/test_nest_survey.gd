extends GutTest
## NestSurvey: what a spot is like as a nesting place, measured from the
## terrain formula and a terrain function. See docs/design/nesting.md.

var _shape: TerrainShape
var _biomes: BiomeSet


func before_all() -> void:
	_shape = TerrainShape.new(1)
	_biomes = BiomeSet.load_content()


## Flat ground at height 0, solid below.
func _flat(p: Vector3) -> float:
	return p.y


## Flat ground at 0 with a round pit `radius` wide and `depth` deep at the origin.
func _pit(radius: float, depth: float) -> Callable:
	return func(p: Vector3) -> float:
		if Vector2(p.x, p.z).length() < radius:
			return p.y + depth
		return p.y


## A closed chamber: a sphere of air 4 m across, 20 m down.
func _chamber(p: Vector3) -> float:
	return maxf(p.y, 4.0 - p.distance_to(Vector3(0.0, -20.0, 0.0)))


func test_ray_directions_are_unit_level_or_upward() -> void:
	var dirs := NestSurvey.ray_directions()
	assert_eq(dirs.size(), NestSurvey.RING_RAYS * NestSurvey.RING_PITCH.size() + 2)
	for d in dirs:
		assert_almost_eq(d.length(), 1.0, 0.0001)
		assert_gte(d.y, 0.0)


func test_open_ground_is_not_enclosed_a_chamber_is() -> void:
	assert_eq(NestSurvey.enclosure_at(_flat, Vector3(0.0, NestSurvey.EYE, 0.0)), 0.0)
	assert_eq(NestSurvey.enclosure_at(_chamber, Vector3(0.0, -23.0 + NestSurvey.EYE, 0.0)), 1.0)


func test_a_pit_encloses_more_the_deeper_it_is() -> void:
	var shallow := NestSurvey.enclosure_at(_pit(3.5, 3.0), Vector3(0.0, -3.0 + NestSurvey.EYE, 0.0))
	var deep := NestSurvey.enclosure_at(_pit(3.5, 10.0), Vector3(0.0, -10.0 + NestSurvey.EYE, 0.0))
	gut.p("pit 3 m: %.2f, pit 10 m: %.2f" % [shallow, deep])
	assert_gt(shallow, 0.2)
	assert_lt(shallow, 0.6, "a shallow pit is not shelter enough for an earth dragon")
	assert_gt(deep, 0.85)
	assert_lt(deep, 1.0, "the sky is still seen straight up")


func test_the_floor_is_found_below_and_above() -> void:
	assert_almost_eq(NestSurvey.floor_height(_flat, Vector3(3.0, 0.9, 3.0)), 0.0, 0.05, "from above")
	assert_almost_eq(NestSurvey.floor_height(_flat, Vector3(3.0, -1.2, 3.0)), 0.0, 0.26, "from just inside the ground")
	assert_almost_eq(NestSurvey.floor_height(_pit(3.5, 10.0), Vector3(0.0, -9.5, 0.0)), -10.0, 0.05, "the pit's floor")
	assert_eq(NestSurvey.floor_height(_flat, Vector3(0.0, 30.0, 0.0)), 30.0, "nothing near: the point itself")


func test_measure_on_the_real_world() -> void:
	# The earth dragons' own nest spot on seed 1: open, on the surface, water near.
	var earth := DragonDef.load_by_id(&"earth")
	var site := NestSites.new(_shape, _biomes).ground_of(earth)
	var started := Time.get_ticks_usec()
	var s := NestSurvey.measure(_shape, _biomes, func(p: Vector3) -> float: return _shape.sdf_at(p.x, p.y, p.z), site)
	gut.p("survey: %s, %.2f, %.2f enclosed, %.1f m down, water %.0f m, %.1f ms" % [s.biome, s.temperature, s.enclosure, s.depth, s.water,
			(Time.get_ticks_usec() - started) / 1000.0])
	assert_true(earth.home_biomes.has(s.biome))
	assert_almost_eq(s.position.y, site.y, 0.3, "the floor is the ground")
	assert_lt(s.depth, 0.5)
	assert_lt(s.enclosure, 0.35, "flat open land")
	assert_lte(s.water, NestSites.WATER_RANGE + NestSurvey.WATER_RING)
	# The same spot with a hollow dug into it (as the edit log would carve it).
	var log := EditLog.new()
	for y: float in [-1.0, -3.0, -5.0, -6.5]:
		log.add(DigOp.remove_sphere(site + Vector3(0.0, y, 0.0), 3.5))
	var dug := func(p: Vector3) -> float: return log.carve(p, _shape.sdf_at(p.x, p.y, p.z))
	var s2 := NestSurvey.measure(_shape, _biomes, dug, site + Vector3(0.0, -9.5, 0.0))
	gut.p("in the hollow: %.2f enclosed, %.1f m down" % [s2.enclosure, s2.depth])
	assert_almost_eq(s2.depth, 10.0, 0.6)
	assert_gt(s2.enclosure, 0.8)
	assert_true(NestRules.is_buildable(NestRules.report(NestDef.of(&"earth"), earth, s2)), "an earth dragon can nest in it")
	assert_false(NestRules.is_buildable(NestRules.report(NestDef.of(&"earth"), earth, s)), "but not on the open ground above")


func test_water_distance() -> void:
	var sea := _shape.find_water(Vector2.ZERO, 1.0)
	assert_eq(NestSurvey.water_distance(_shape, sea, 100.0), 0.0, "standing in it")
	var land := _shape.find_land(Vector2.ZERO)
	var d := NestSurvey.water_distance(_shape, land, 400.0)
	var near := NestSurvey.water_distance(_shape, land, 20.0)
	if is_inf(d):
		assert_true(is_inf(near))
	else:
		assert_gt(d, 0.0)
		assert_true(is_inf(near) or near <= 20.0)


func test_flatness() -> void:
	assert_almost_eq(NestSurvey.flatness_at(_flat, Vector3.ZERO), 0.0, 0.1, "flat ground")
	var slope := func(p: Vector3) -> float: return p.y - p.x * 0.4
	assert_almost_eq(NestSurvey.flatness_at(slope, Vector3.ZERO), 2.0, 0.15, "a slope: 0.4 × 5 m")
	var cliff := func(p: Vector3) -> float: return p.y + (20.0 if p.x > 1.5 else 0.0)
	assert_almost_eq(NestSurvey.flatness_at(cliff, Vector3.ZERO), NestSurvey.FLOOR_DROP, 0.01, "a drop counts as FLOOR_DROP")
	var wall := func(p: Vector3) -> float: return p.y if p.x < 1.5 else -1.0
	assert_almost_eq(NestSurvey.flatness_at(wall, Vector3.ZERO), 0.0, 0.1, "a wall beside it is left out")
	var levelled := EditLog.new()
	levelled.add(DigOp.level(Vector3.ZERO, 3.6))
	var swept := func(p: Vector3) -> float: return levelled.carve(p, p.y - p.x * 0.4)
	assert_lt(NestSurvey.flatness_at(swept, Vector3.ZERO), 0.3, "one sweep's level flattens the slope")

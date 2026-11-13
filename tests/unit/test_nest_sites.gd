extends GutTest
## Nest sites (NestSites): found from the seed alone, in the species' home
## biomes, on flat land near water. See docs/design/life_cycle.md.

var _shape: TerrainShape
var _biomes: BiomeSet


func before_all() -> void:
	_shape = TerrainShape.new(1)
	_biomes = BiomeSet.load_content()


func test_every_species_has_a_good_nest_on_seed_1() -> void:
	var sites := NestSites.new(_shape, _biomes)
	for id in ContentRegistry.ids(&"dragons"):
		var def := DragonDef.load_by_id(id)
		var started := Time.get_ticks_usec()
		var p := sites.site_of(def)
		gut.p("%s nest at %s (%.0f m out), %.0f ms" % [id, p, p.length(), (Time.get_ticks_usec() - started) / 1000.0])
		assert_ne(p, Vector2.INF, "%s has a nest" % id)
		if p == Vector2.INF:
			continue
		assert_true(NestSites.qualifies(_shape, _biomes, def.home_biomes, p), "%s nest qualifies" % id)
		assert_true(def.home_biomes.has(_biomes.biome_at(_shape, p.x, p.y).id), "%s nest in a home biome" % id)
		assert_gte(_shape.height_at(p.x, p.y), NestSites.MIN_HEIGHT, "%s nest on land" % id)
		assert_lte(NestSites.bump(_shape, p), NestSites.MAX_BUMP, "%s nest flat" % id)
		var water := NestSites.water_near(_shape, p)
		assert_lte(water.distance_to(p), NestSites.WATER_RANGE, "%s nest near water" % id)
		assert_lte(p.length(), NestSites.MAX_RADIUS * sqrt(2.0), "%s nest within range" % id)


func test_same_seed_same_nest_other_seed_other_nest() -> void:
	var fire := DragonDef.load_by_id(&"fire")
	var a := NestSites.new(TerrainShape.new(1), _biomes).site_of(fire)
	var b := NestSites.new(TerrainShape.new(1), _biomes).site_of(fire)
	assert_eq(a, b)
	var c := NestSites.new(TerrainShape.new(7), _biomes).site_of(fire)
	assert_ne(a, c, "another world has its nest elsewhere")


func test_cached_and_on_the_ground() -> void:
	var sites := NestSites.new(_shape, _biomes)
	var earth := DragonDef.load_by_id(&"earth")
	var p := sites.site_of(earth)
	assert_eq(sites.site_of(earth), p)
	var g := sites.ground_of(earth)
	assert_eq(Vector2(g.x, g.z), p)
	assert_almost_eq(g.y, _shape.height_at(p.x, p.y), 0.001)


func test_no_home_biome_no_nest() -> void:
	var none: Array[StringName] = []
	assert_eq(NestSites.search(_shape, _biomes, none), Vector2.INF)
	var missing: Array[StringName] = [&"no_such_biome"]
	var started := Time.get_ticks_msec()
	assert_eq(NestSites.search(_shape, _biomes, missing), Vector2.INF)
	gut.p("full search without a match: %d ms" % (Time.get_ticks_msec() - started))


func test_sea_and_steep_spots_do_not_qualify() -> void:
	var all: Array[StringName] = []
	for b in _biomes.all():
		all.append(b.id)
	var sea := _shape.find_water(Vector2.ZERO, 5.0)
	assert_false(NestSites.qualifies(_shape, _biomes, all, sea), "not in the sea")
	# A steep spot: look for one along a line.
	var steep := Vector2.INF
	for i in 400:
		var p := Vector2(i * 37.0, i * 11.0)
		if _shape.height_at(p.x, p.y) > 5.0 and NestSites.bump(_shape, p) > NestSites.MAX_BUMP * 2.0:
			steep = p
			break
	assert_ne(steep, Vector2.INF, "found a steep spot to test")
	assert_false(NestSites.qualifies(_shape, _biomes, all, steep), "not on a slope")


func test_egg_offsets() -> void:
	assert_eq(NestSites.egg_offset(0), Vector2.ZERO)
	for n in range(1, 7):
		assert_almost_eq(NestSites.egg_offset(n).length(), NestSites.EGG_RING, 0.001)
	assert_gt(NestSites.egg_offset(1).distance_to(NestSites.egg_offset(2)), 1.5, "siblings' eggs apart")

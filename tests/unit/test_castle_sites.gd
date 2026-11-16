extends GutTest
## CastleSites: where human castles stand, from the seed alone: in a biome
## humans build in, on dry and flat enough ground, clear of nests and lairs.
## See docs/design/castles.md.

## Cells looked at: 9 x 9 round the world's middle (22.5 km across).
const SPAN := 4

var _shape: TerrainShape
var _biomes: BiomeSet
var _nests: Array[Vector2] = []
var _territories: Territories
var _sites: CastleSites
var _all: Array[CastleSite] = []


func before_all() -> void:
	_shape = TerrainShape.new(1)
	_biomes = BiomeSet.load_content()
	var species: Array[DragonDef] = []
	var nest_sites := NestSites.new(_shape, _biomes)
	for id in ContentRegistry.ids(&"dragons"):
		var def := DragonDef.load_by_id(id)
		species.append(def)
		if nest_sites.site_of(def) != Vector2.INF:
			_nests.append(nest_sites.site_of(def))
	_territories = Territories.new(_shape, _biomes, species, _nests, GrowthRules.stages())
	_sites = _new_sites(_shape)
	var started := Time.get_ticks_usec()
	for x in range(-SPAN, SPAN + 1):
		for z in range(-SPAN, SPAN + 1):
			var s := _sites.site_of(Vector2i(x, z))
			if s != null:
				_all.append(s)
	gut.p("%d castles in %d cells, %.2f ms a cell" % [_all.size(), (SPAN * 2 + 1) ** 2,
			(Time.get_ticks_usec() - started) / 1000.0 / (SPAN * 2 + 1) ** 2])


func _new_sites(shape: TerrainShape) -> CastleSites:
	var terr := _territories if shape == _shape else Territories.new(shape, _biomes, [], [])
	return CastleSites.new(shape, _biomes, _nests, terr)


func test_cells_and_ids() -> void:
	assert_eq(CastleSites.cell_of(10.0, -10.0), Vector2i(0, -1))
	assert_eq(CastleSites.centre_of(Vector2i(0, -1)), Vector2(CastleSites.CELL * 0.5, -CastleSites.CELL * 0.5))
	assert_eq(CastleSites.id_of(Vector2i(4, -2)), &"4_-2")
	for s in _all:
		assert_eq(_sites.by_id(s.id), s, "found again by id %s" % s.id)
	assert_null(_sites.by_id(&"nonsense"))


func test_styles_set_biomes_and_footprint() -> void:
	assert_false(_sites.defs.is_empty(), "castle styles in content")
	assert_lte(_sites.footprint, CastleSites.FOOTPRINT)
	for def in _sites.defs:
		assert_lte(def.footprint, _sites.footprint, "%s fits the checked footprint" % def.id)
		for biome_id: Variant in def.biome_weights:
			assert_true(_sites.build_biomes.has(StringName(str(biome_id))))
	var styles := {}
	for s in _all:
		styles[s.def.id] = int(styles.get(s.def.id, 0)) + 1
	gut.p("styles: %s" % styles)
	assert_eq(styles.size(), _sites.defs.size(), "every style is built somewhere")


func test_enough_castles_but_not_everywhere() -> void:
	var share := float(_all.size()) / (SPAN * 2 + 1) ** 2
	gut.p("share of cells with a castle: %.2f" % share)
	for s in _all:
		gut.p(s.describe())
	assert_gt(share, 0.15, "castles are found in the world")
	assert_lte(share, CastleSites.CHANCE, "no more than the share of cells")


func test_sites_are_dry_flat_and_in_a_human_biome() -> void:
	var half := _sites.footprint * 0.5
	for s in _all:
		var label := s.describe()
		assert_eq(CastleSites.cell_of(s.centre.x, s.centre.z), s.cell, "%s: lies in its cell" % label)
		var biome := _biomes.biome_at(_shape, s.centre.x, s.centre.z).id
		assert_not_null(s.def, "%s: has a style" % label)
		if s.def != null:
			assert_gt(float(s.def.biome_weights.get(biome, 0.0)), 0.0, "%s: its style is built in %s" % [label, biome])
			assert_eq(s.footprint, s.def.footprint, "%s: the style's footprint" % label)
		assert_lte(s.ground_high - s.ground_low, CastleSites.MAX_BUMP, "%s: flat enough" % label)
		assert_almost_eq(s.base, s.ground_high + CastleSites.PLINTH_LIFT, 0.001, "%s: plinth on the high ground" % label)
		assert_almost_eq(s.centre.y, s.base, 0.001)
		# Corners and middle are dry and between the low and high ground.
		for corner: Vector2 in [Vector2.ZERO, Vector2(-half, -half), Vector2(half, -half), Vector2(-half, half), Vector2(half, half)]:
			var p := Vector2(s.centre.x, s.centre.z) + corner.rotated(s.yaw)
			var h := _shape.height_at(p.x, p.y)
			assert_gte(h, CastleSites.MIN_HEIGHT, "%s: dry at %s" % [label, corner])
			assert_between(h, s.ground_low - 0.001, s.ground_high + 0.001, "%s: ground at %s" % [label, corner])


func test_sites_keep_clear_of_nests_and_lairs() -> void:
	for s in _all:
		var at := Vector2(s.centre.x, s.centre.z)
		for nest in _nests:
			assert_gte(nest.distance_to(at), CastleSites.CLEARANCE, "%s: clear of nest" % s.id)
		var t := _territories.nearest(s.centre, CastleSites.CLEARANCE + 1000.0)
		if t != null:
			assert_gte(Territories.flat(t.lair, s.centre), CastleSites.CLEARANCE, "%s: clear of lair" % s.id)


func test_covers_turns_with_the_castle() -> void:
	var s := CastleSite.new()
	s.centre = Vector3(100.0, 10.0, 200.0)
	s.footprint = 40.0
	s.yaw = PI / 4.0
	assert_true(s.covers(100.0, 200.0))
	# Along the turned x axis, 19 m out is inside, 21 m out is not.
	var axis := Vector2(1.0, 0.0).rotated(s.yaw)
	assert_true(s.covers(100.0 + axis.x * 19.0, 200.0 + axis.y * 19.0))
	assert_false(s.covers(100.0 + axis.x * 21.0, 200.0 + axis.y * 21.0))
	assert_true(s.covers(100.0 + axis.x * 21.0, 200.0 + axis.y * 21.0, 2.0), "a margin widens it")
	# Along the world's x axis the turned square reaches its corner, 28 m out.
	assert_true(s.covers(127.0, 200.0))
	assert_false(s.covers(130.0, 200.0))


func test_near_nearest_and_covering() -> void:
	if _all.is_empty():
		fail_test("no castles to look at")
		return
	var s := _all[0]
	var found := _sites.near(s.centre + Vector3(30.0, 0.0, 0.0), 100.0)
	assert_true(found.has(s), "near finds it")
	assert_eq(_sites.nearest(s.centre + Vector3(50.0, 0.0, 50.0)), s)
	assert_eq(_sites.covering(s.centre.x, s.centre.z), s)
	assert_null(_sites.covering(s.centre.x + CastleSites.FOOTPRINT * 2.0, s.centre.z))
	# The frame and `covers` turn the same way.
	var corner := s.transform() * Vector3(s.footprint * 0.5 - 0.5, 0.0, s.footprint * 0.5 - 0.5)
	assert_true(s.covers(corner.x, corner.z), "a local corner is inside")
	var past := s.transform() * Vector3(s.footprint * 0.5 + 0.5, 0.0, 0.0)
	assert_false(s.covers(past.x, past.z), "a local point past the side is outside")
	var all_near := _sites.near(Vector3.ZERO, CastleSites.CELL * 3.0)
	for i in range(1, all_near.size()):
		assert_lte(CastleSites.flat(all_near[i - 1].centre, Vector3.ZERO), CastleSites.flat(all_near[i].centre, Vector3.ZERO), "nearest first")


func test_same_seed_same_castles_other_seed_others() -> void:
	var again := _new_sites(TerrainShape.new(1))
	again.territories = _territories
	var other := _new_sites(TerrainShape.new(7))
	var differ := 0
	for x in range(-2, 3):
		for z in range(-2, 3):
			var cell := Vector2i(x, z)
			var a := _sites.site_of(cell)
			var b := again.site_of(cell)
			assert_eq(a == null, b == null, "cell %s" % cell)
			if a != null and b != null:
				assert_eq(a.centre, b.centre)
				assert_eq(a.yaw, b.yaw)
				assert_eq(a.layout_seed, b.layout_seed)
			var c := other.site_of(cell)
			if (a == null) != (c == null) or (a != null and a.centre != c.centre):
				differ += 1
	assert_gt(differ, 3, "another world has other castles")

extends GutTest
## AncientTreeSites: where the ancient trees stand, from the seed alone:
## uncommon, on dry gentle ground, clear of castles, nests and lairs, the
## same on every machine. See docs/design/ancient_trees.md, decision 4.

## Cells looked at: 13 x 13 round the world's middle (~13 km across).
const SPAN := 6

var _shape: TerrainShape
var _biomes: BiomeSet
var _castles: CastleSites
var _nests: Array[Vector2] = []
var _sites: AncientTreeSites
var _all: Array[AncientTreeSite] = []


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
	var terr := Territories.new(_shape, _biomes, species, _nests, GrowthRules.stages())
	_castles = CastleSites.new(_shape, _biomes, _nests, terr)
	_sites = AncientTreeSites.new(_shape, _biomes, _castles, _nests)
	var started := Time.get_ticks_usec()
	for x in range(-SPAN, SPAN + 1):
		for z in range(-SPAN, SPAN + 1):
			var s := _sites.site_of(Vector2i(x, z))
			if s != null:
				_all.append(s)
	var kinds := {}
	for s in _all:
		kinds[s.def.id] = kinds.get(s.def.id, 0) + 1
	gut.p("%d trees in %d cells (%.2f ms a cell): %s" % [_all.size(), (SPAN * 2 + 1) ** 2,
			(Time.get_ticks_usec() - started) / 1000.0 / (SPAN * 2 + 1) ** 2, kinds])


func test_trees_are_uncommon_but_there() -> void:
	var cells := (SPAN * 2 + 1) ** 2
	assert_gt(_all.size(), 4, "some trees in ~170 km2")
	assert_lt(_all.size(), cells * 0.3, "but in under a third of the cells")


func test_a_tree_stands_on_dry_gentle_ground_in_its_biome() -> void:
	for s in _all:
		var ground := _shape.height_at(s.foot.x, s.foot.z)
		assert_gt(ground, TerrainShape.SEA_LEVEL + AncientTreeSites.MIN_HEIGHT - 0.01, "%s dry" % s.id)
		assert_lt(s.foot.y, ground, "%s: the foot is under the ground" % s.id)
		assert_gt(s.foot.y, ground - AncientTreeSites.MAX_BUMP - AncientTreeSites.FOOT_SINK - 0.01, "%s: not deep under it" % s.id)
		var biome := _biomes.biome_at(_shape, s.foot.x, s.foot.z)
		assert_eq(biome.id, s.biome, "%s in its biome" % s.id)
		assert_eq(biome.ancient_tree, s.def.id, "%s: the biome's kind" % s.id)


func test_trees_keep_clear_of_castles_and_nests() -> void:
	for s in _all:
		for c in _castles.near(s.foot, AncientTreeSites.CASTLE_CLEARANCE):
			fail_test("%s is %.0f m from castle %s" % [s.id, s.flat_distance(c.centre), c.id])
		for n in _nests:
			assert_gt(n.distance_to(Vector2(s.foot.x, s.foot.z)), AncientTreeSites.NEST_CLEARANCE, "%s clear of a nest" % s.id)
	assert_true(true)


func test_the_same_seed_gives_the_same_trees() -> void:
	var again := AncientTreeSites.new(TerrainShape.new(1), _biomes, _castles, _nests)
	for s in _all:
		var t := again.site_of(s.cell)
		assert_not_null(t)
		if t != null:
			assert_eq(t.foot, s.foot)
			assert_eq(t.yaw, s.yaw)
			assert_eq(t.def, s.def)


func test_another_seed_gives_other_trees() -> void:
	var other := AncientTreeSites.new(TerrainShape.new(2), _biomes)
	var same := 0
	for s in _all:
		var t := other.site_of(s.cell)
		if t != null and t.foot.is_equal_approx(s.foot):
			same += 1
	assert_eq(same, 0)


func test_lookups_find_the_tree() -> void:
	assert_false(_all.is_empty())
	if _all.is_empty():
		return
	var s := _all[0]
	assert_eq(_sites.by_id(s.id), s)
	assert_null(_sites.by_id(&"castle_1_2"))
	assert_eq(_sites.nearest(s.foot + Vector3(30, 0, 0)), s)
	assert_eq(_sites.covering(s.foot.x + 5.0, s.foot.z), s)
	assert_true(_sites.near(s.foot, 1.0).has(s))


func test_the_terrain_union_sees_the_tree() -> void:
	if _all.is_empty():
		return
	var s := _all[0]
	assert_lt(_sites.sdf(s.foot + Vector3(0, 60, 0)), 0.0, "inside the trunk")
	assert_gt(_sites.sdf(s.crown_point() + Vector3(0, 3, 0)), 0.0, "air over the crown floor")
	assert_lt(_sites.sdf(s.crown_point() + Vector3(0, -1, 0)), 0.0, "wood under it")
	assert_true(s.in_crown(s.crown_point() + Vector3(1, 2, 0)))
	assert_eq(_sites.sdf(Vector3(s.foot.x + 3000.0, 50.0, s.foot.z)) == INF or _sites.sdf(Vector3(s.foot.x + 3000.0, 50.0, s.foot.z)) > 100.0, true, "far away: no tree")


func test_local_and_world_frames_round_trip() -> void:
	var s := AncientTreeSite.new()
	s.foot = Vector3(100, 20, -50)
	s.yaw = 1.1
	var p := Vector3(3, 40, -7)
	assert_true(s.to_world(s.to_local(p)).is_equal_approx(p))


func test_the_floor_under_a_point_in_the_crown_is_the_crown_floor() -> void:
	if _all.is_empty():
		return
	var s := _all[0]
	var crown := s.crown_point()
	var ground := _shape.height_at(s.foot.x, s.foot.z)
	assert_almost_eq(s.floor_below(crown + Vector3(2, 6, 1), ground), crown.y, 0.3, "from over it")
	assert_almost_eq(s.floor_below(crown + Vector3(2, -0.6, 1), ground), crown.y, 0.3, "from just inside it")
	var off := s.to_world(Vector3(s.shape.reach + 20.0, s.shape.crown_floor(), 0.0))
	assert_true(is_nan(s.floor_below(off, ground)), "nothing out past its reach")

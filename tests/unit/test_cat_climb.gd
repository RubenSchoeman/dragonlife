extends GutTest
## CatClimb: big cats climb trees (owner request 2026-11-26) — a plain tree
## to rest in, an ancient tree's trunk to its crown floor and back down, and
## the brain's choices. See docs/design/fauna.md, "Big cats".


## Flat ground with one plain tree (base at TREE) to rest in, and maybe an
## ancient tree.
class TreeTerrain:
	extends CreatureTerrain
	var plain := true
	var site: AncientTreeSite

	func rest_tree(from: Vector3) -> Dictionary:
		if site != null:
			return grounded(CatClimb.ancient_tree(site, from, 0.0))
		return CatClimb.plain_tree(TREE, 1.0, 5.0, from) if plain else {}

	func tree_at(x: float, z: float) -> AncientTreeSite:
		if site != null and Vector2(x - site.foot.x, z - site.foot.z).length() < site.shape.reach:
			return site
		return null

	func sample_near(x: float, z: float, y: float) -> Vector2:
		if site != null and y > 2.0:
			var top := site.floor_below(Vector3(x, y, z), 0.0)
			if not is_nan(top) and top > 0.0:
				return Vector2(top, 0.0)
		return sample(x, z)


const TREE := Vector3(10.0, 0.0, 0.0)


func _cat() -> FaunaDef:
	return ContentRegistry.get_def("fauna", &"leopard") as FaunaDef


func _site() -> AncientTreeSite:
	var site := AncientTreeSite.new()
	site.def = ContentRegistry.get_def("ancient_trees", &"elder_oak") as AncientTreeDef
	site.shape = AncientTreeShape.new(site.def)
	site.foot = Vector3(40.0, 0.0, 0.0)
	return site


func test_the_cats_climb() -> void:
	for id: StringName in [&"leopard", &"snow_leopard", &"black_panther"]:
		var def := ContentRegistry.get_def("fauna", id) as FaunaDef
		assert_true(def.climbs_trees, "%s climbs trees" % id)
		assert_gt(def.climb_speed, 1.0)
	assert_false((ContentRegistry.get_def("fauna", &"wolf") as FaunaDef).climbs_trees, "a wolf does not")


func test_a_plain_tree_is_climbed_on_the_near_side_under_its_crown() -> void:
	var t := CatClimb.plain_tree(TREE, 1.2, 5.0, Vector3.ZERO)
	var foot: Vector3 = t["foot"]
	var top: Vector3 = t["top"]
	assert_lt(foot.x, TREE.x, "the side facing the cat")
	assert_almost_eq(foot.distance_to(TREE), CatClimb.BARK_GAP * 1.2, 0.001, "by the trunk")
	assert_almost_eq(top.y, 5.0 * 1.2 + CatClimb.INTO_CROWN, 0.001, "up in the crown")
	assert_null(t["site"])


func test_up_rest_and_down_a_plain_tree() -> void:
	var c := Creature.new()
	c.def = _cat()
	var t := CatClimb.plain_tree(TREE, 1.0, 5.0, Vector3.ZERO)
	c.position = t["foot"]
	CatClimb.start(c, t)
	assert_true(CatClimb.in_tree(c))
	assert_almost_eq(c.yaw, -PI * 0.5, 0.01, "faces the trunk (+X)")
	var steps := 0
	while c.tree_climb != 0 and steps < 200:
		CatClimb.step(c, 0.1)
		steps += 1
	assert_true(CatClimb.resting(c), "at the top")
	assert_almost_eq(c.position.y, (t["top"] as Vector3).y, 0.001)
	assert_almost_eq(steps * 0.1, (t["top"] as Vector3).y / c.def.climb_speed, 0.11, "at its climb speed")
	CatClimb.step(c, 1.0)
	assert_almost_eq(c.position.y, (t["top"] as Vector3).y, 0.001, "resting, it stays put")
	CatClimb.climb_down(c)
	assert_almost_eq(c.yaw, PI * 0.5, 0.01, "faces away to come down head first")
	for i in 200:
		CatClimb.step(c, 0.1)
		if not CatClimb.in_tree(c):
			break
	assert_false(CatClimb.in_tree(c), "down and out of the tree")
	assert_eq(c.position, t["foot"] as Vector3)


func test_up_and_down_an_ancient_tree() -> void:
	var site := _site()
	var c := Creature.new()
	c.def = _cat()
	var t := CatClimb.ancient_tree(site, Vector3(0.0, 0.0, 0.0), 0.0)
	c.position = t["foot"]
	CatClimb.start(c, t)
	var lowest_up := INF
	for i in 1000:
		CatClimb.step(c, 0.25)
		if c.tree_climb == 0:
			break
		lowest_up = minf(lowest_up, site.sdf(c.position))
	assert_true(CatClimb.resting(c), "on the crown floor")
	assert_almost_eq(site.to_local(c.position).y, site.shape.crown_floor(), 0.01)
	CatClimb.climb_down(c)
	var lowest := INF
	for i in 1000:
		CatClimb.step(c, 0.25)
		if not CatClimb.in_tree(c):
			break
		lowest = minf(lowest, site.sdf(c.position))
	assert_false(CatClimb.in_tree(c), "down the trunk")
	assert_almost_eq(c.position.y, (t["foot"] as Vector3).y, 0.01, "to the ground")
	# The raiders' way up passes through low limbs and the branches at the
	# top; the way down keeps to the same line.
	assert_gt(lowest, lowest_up - 1.0, "no deeper in the wood going down than up (%.1f, %.1f)" % [lowest, lowest_up])


func test_resting_it_comes_down_for_a_foe_or_when_the_rest_is_over() -> void:
	var c := Creature.new()
	c.def = _cat()
	var t := CatClimb.plain_tree(TREE, 1.0, 5.0, Vector3.ZERO)
	c.position = t["top"]
	c.tree = t
	c.tree_climb = 0
	c.timer = 10.0
	var s := CreatureSenses.new()
	assert_true(CatClimb.think(c, s, false))
	assert_true(CatClimb.resting(c), "rests while its time lasts")
	s.foe_target = 7
	CatClimb.think(c, s, false)
	assert_eq(c.tree_climb, -1, "a foe: down")
	c.tree_climb = 0
	s.foe_target = 0
	CatClimb.think(c, s, true)
	assert_eq(c.tree_climb, -1, "hungry with prey near: down")
	c.tree_climb = 0
	c.timer = 0.0
	CatClimb.think(c, s, false)
	assert_eq(c.tree_climb, -1, "rest over: down")


func test_a_foe_up_its_own_ancient_tree_it_goes_after_on_the_crown() -> void:
	var c := Creature.new()
	c.def = _cat()
	var site := _site()
	c.tree = CatClimb.ancient_tree(site, Vector3.ZERO, 0.0)
	c.position = c.tree["top"]
	c.timer = 10.0
	var s := CreatureSenses.new()
	s.foe_target = 7
	s.foe_up_here = true
	assert_false(CatClimb.think(c, s, false), "left to the predator rules (chase)")
	assert_false(CatClimb.in_tree(c), "off its rest spot, on the crown floor")


func test_sim_a_cat_goes_to_rest_up_a_tree_and_comes_down() -> void:
	var sim := FaunaSim.new(TreeTerrain.new())
	var cat := sim.spawn(_cat(), 1.0, Vector3.ZERO)
	cat.full = 10000.0  # not hunting
	var viewers: Array[Vector3] = [Vector3.ZERO]
	var none: Array[Dictionary] = []
	var top := -INF
	var was_up := false
	var came_down := false
	for i in 4000:
		sim.step(0.1, viewers, none, none)
		top = maxf(top, cat.position.y)
		if CatClimb.resting(cat):
			was_up = true
		if was_up and not CatClimb.in_tree(cat):
			came_down = true
			break
	assert_true(was_up, "it went up the tree to rest (highest %.1f m)" % top)
	assert_almost_eq(top, 5.0 + CatClimb.INTO_CROWN, 0.01)
	assert_true(came_down, "and came down again")
	assert_almost_eq(cat.position.y, 0.0, 0.01, "to the ground")


func test_sim_a_cat_climbs_after_a_foe_up_an_ancient_tree() -> void:
	var terrain := TreeTerrain.new()
	terrain.site = _site()
	var sim := FaunaSim.new(terrain)
	var crown := terrain.site.to_world(terrain.site.shape.floor_point(Vector2(-1.0, 0.0)))
	var foe := sim.spawn(ContentRegistry.get_def("fauna", &"wolf") as FaunaDef, 1.0, crown)
	foe.tired = 1000.0
	var cat := sim.spawn(_cat(), 1.0, terrain.site.foot + Vector3(-20.0, 0.0, 0.0))
	var viewers: Array[Vector3] = [Vector3.ZERO]
	var none: Array[Dictionary] = []
	sim.dragon_attacked(foe.id)
	var climbed := false
	for i in 1500:
		foe.position = crown  # it waits up there
		sim.dragon_foes[foe.id] = sim.time + 30.0
		sim.step(0.1, viewers, none, none)
		climbed = climbed or (CatClimb.in_tree(cat) and cat.tree_climb > 0)
		if cat.position.distance_to(crown) < 3.0:
			break
	assert_true(climbed, "it climbed the trunk")
	assert_lt(cat.position.distance_to(crown), 3.0, "and reached the foe on the crown floor (%.1f m off)" % cat.position.distance_to(crown))

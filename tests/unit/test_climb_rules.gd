extends GutTest
## ClimbRules and HumanMotion's climbing (CLING): a human grabs steep wood it
## walks into, climbs up it slowly, goes out along an underside, stands on a
## floor, lets go with a jump. See docs/design/ancient_trees.md, decision 10.

const DT := 1.0 / 60.0


## A trunk face: wood to the -z side of the body (normal +z), `gap` away.
func _trunk(gap: float = 0.1) -> Dictionary:
	return {"gap": gap, "normal": Vector3(0, 0, 1), "out": Vector3(0, 0, 1), "speed": 0.7}


func _keys(forward: float, side: float = 0.0, flap: bool = false) -> DragonInput:
	var i := DragonInput.new()
	i.move = Vector2(side, forward)
	i.flap = flap
	i.look_yaw = 0.0  # facing -z: into the trunk
	return i


func test_grabs_steep_wood_it_moves_into_only() -> void:
	assert_true(ClimbRules.grabs(_trunk(), Vector3(0, 0, -1)), "walking into it")
	assert_false(ClimbRules.grabs(_trunk(), Vector3(0, 0, 1)), "walking away")
	assert_false(ClimbRules.grabs(_trunk(), Vector3(1, 0, 0)), "walking along it")
	assert_false(ClimbRules.grabs(_trunk(2.0), Vector3(0, 0, -1)), "too far off")
	assert_false(ClimbRules.grabs({}, Vector3(0, 0, -1)), "no wood")
	var floor := {"gap": 0.1, "normal": Vector3(0, 1, 0), "out": Vector3(1, 0, 0), "speed": 0.7}
	assert_false(ClimbRules.grabs(floor, Vector3(0, 0, -1)), "a floor is walked on")


func test_up_along_a_trunk_is_up_and_under_a_floor_is_out() -> void:
	assert_true(ClimbRules.up_along(Vector3(0, 0, 1), Vector3(0, 0, 1)).is_equal_approx(Vector3.UP))
	assert_true(ClimbRules.up_along(Vector3(0, -1, 0), Vector3(1, 0, 0)).is_equal_approx(Vector3(1, 0, 0)), "under: outward")
	var v := ClimbRules.velocity({"gap": ClimbRules.HOLD, "normal": Vector3(0, -1, 0), "out": Vector3(1, 0, 0)}, 1.0, 0.0, 0.7)
	assert_almost_eq(v.x, 0.7, 0.001, "crawls out along the underside")


func test_a_human_climbs_a_trunk_slowly_and_comes_down() -> void:
	var m := HumanMotion.new()
	m.step(_keys(1.0), true, -1.0, DT, _trunk())
	assert_eq(m.mode, DragonMode.CLING, "it holds on")
	for i in 60:
		m.step(_keys(1.0), false, -1.0, DT, _trunk(ClimbRules.HOLD))
	assert_almost_eq(m.velocity.y, 0.7, 0.01, "up at the tree's climb speed")
	assert_lt(m.velocity.length(), m.def.walk_speed, "slower than walking")
	m.step(_keys(0.0), false, -1.0, DT, _trunk(ClimbRules.HOLD))
	assert_almost_eq(m.velocity.length(), 0.0, 0.01, "hangs on, still, with no key held")
	m.step(_keys(-1.0), false, -1.0, DT, _trunk(ClimbRules.HOLD))
	assert_almost_eq(m.velocity.y, -0.7, 0.01, "down as slowly")
	m.step(_keys(-1.0), true, -1.0, DT, _trunk(ClimbRules.HOLD))
	assert_eq(m.mode, DragonMode.GROUND, "at the bottom it stands")


func test_it_stands_on_a_floor_and_lets_go_with_a_jump() -> void:
	var m := HumanMotion.new()
	m.step(_keys(1.0), true, -1.0, DT, _trunk())
	var top := {"gap": 0.1, "normal": Vector3(0, 1, 0), "out": Vector3(0, 0, 1), "speed": 0.7}
	m.step(_keys(1.0), true, -1.0, DT, top)
	assert_eq(m.mode, DragonMode.GROUND, "on top it stands")
	m.step(_keys(1.0), true, -1.0, DT, _trunk())
	assert_eq(m.mode, DragonMode.CLING)
	m.step(_keys(0.0, 0.0, true), false, -1.0, DT, _trunk(ClimbRules.HOLD))
	assert_eq(m.mode, DragonMode.AIR, "a jump lets go")
	assert_gt(m.velocity.z, 0.0, "pushed off the wood")
	var n := HumanMotion.new()
	n.step(_keys(1.0), true, -1.0, DT, _trunk())
	n.step(_keys(1.0), false, -1.0, DT, {})
	assert_eq(n.mode, DragonMode.AIR, "the wood gone: it falls")


func test_no_climbing_on_a_horse() -> void:
	var m := HumanMotion.new()
	m.horse = FaunaDef.new()
	m.step(_keys(1.0), true, -1.0, DT, _trunk())
	assert_ne(m.mode, DragonMode.CLING)


func test_the_server_refuses_a_fast_climb() -> void:
	assert_true(ClimbRules.rate_ok(ClimbRules.fastest_climb()))
	assert_false(ClimbRules.rate_ok(ClimbRules.fastest_climb() + 2.0))
	var from := DragonState.new()
	from.mode = DragonMode.CLING
	var to := DragonState.new()
	to.mode = DragonMode.CLING
	var h := HumanBody.new()
	assert_eq(h.move_refusal(-1.0, from, to, 5.0), "climbing too fast")
	assert_eq(h.move_refusal(-1.0, from, to, 0.5), "")
	h.free()


func test_a_trees_surface_probe() -> void:
	var site := AncientTreeSite.new()
	site.def = ContentRegistry.get_def("ancient_trees", &"elder_oak")
	site.shape = AncientTreeShape.new(site.def)
	var r := site.shape.trunk_radius_at(40.0)
	var p := Vector3(0.0, 40.0, r + 0.4).rotated(Vector3.UP, 0.7)
	var probe := site.surface_at(p, 0.3)
	assert_false(probe.is_empty())
	assert_almost_eq(float(probe["gap"]), site.sdf(p) - 0.3, 0.001, "the gap past the radius")
	assert_lt(float(probe["gap"]), 0.5, "close to the bark")
	assert_gt((probe["normal"] as Vector3).dot(Vector3(p.x, 0, p.z).normalized()), 0.9, "the normal points out of the trunk")
	assert_true(site.surface_at(Vector3(500, 40, 0), 0.3).is_empty(), "nothing far off")


func test_under_the_top_branches_it_hauls_up_to_the_crown_floor() -> void:
	var shape := AncientTreeShape.new(ContentRegistry.get_def("ancient_trees", &"elder_oak"))
	var top := shape.crown_floor()
	var r := shape.trunk_radius_at(top - 10.0)
	assert_true(ClimbRules.in_haul_zone(shape, Vector3(r + 1.0, top - 10.0, 0.0)), "by the trunk under the crown")
	assert_false(ClimbRules.in_haul_zone(shape, Vector3(r + 1.0, 40.0, 0.0)), "not low on the trunk")
	assert_false(ClimbRules.in_haul_zone(shape, Vector3(r + 15.0, top - 10.0, 0.0)), "not out on a branch")
	var under := {"gap": 0.1, "normal": Vector3(0, -0.8, 0.6).normalized(), "out": Vector3(0, 0, 1), "speed": 0.7,
			"haul": true, "haul_to": Vector3(0, 10, 1)}
	assert_true(ClimbRules.hauls(under, 1.0, false), "under an overhang, pressing up")
	assert_false(ClimbRules.hauls(under, 0.0, false), "not without pressing up")
	var face := under.duplicate()
	face["normal"] = Vector3(0, 0, 1)
	assert_false(ClimbRules.hauls(face, 1.0, false), "not on open bark")
	assert_true(ClimbRules.hauls(face, 1.0, true), "but goes on once hauling")
	var m := HumanMotion.new()
	m.mode = DragonMode.CLING
	m.step(_keys(1.0), false, -1.0, DT, under)
	assert_true(m.hauling, "the motion hauls")
	assert_almost_eq(m.velocity.length(), 0.7, 0.01, "at the climb speed")
	var there := under.duplicate()
	there["haul_to"] = Vector3(0, 0.2, 0)
	m.step(_keys(1.0), false, -1.0, DT, there)
	assert_false(m.hauling)
	assert_eq(m.mode, DragonMode.GROUND, "and stands on the crown floor")


func _site() -> AncientTreeSite:
	var site := AncientTreeSite.new()
	site.def = ContentRegistry.get_def("ancient_trees", &"elder_oak")
	site.shape = AncientTreeShape.new(site.def)
	site.foot = Vector3(50.0, 10.0, -20.0)
	site.yaw = 0.6
	return site


func test_a_raider_climbs_straight_up_its_side_and_out_onto_the_crown() -> void:
	var site := _site()
	var from := site.foot + Vector3(40.0, 0.0, 0.0)
	var foot := ClimbRules.npc_foot(site, from, 10.0)
	assert_almost_eq(site.flat_distance(foot), site.shape.trunk_radius_at(0.0) + ClimbRules.NPC_GAP, 0.01, "at the bark")
	assert_gt((foot - site.foot).dot(from - site.foot), 0.0, "on its side of the trunk")
	var p := foot
	var steps := 0
	while not ClimbRules.npc_at_top(site, p) and steps < 100000:
		var before := p
		p = ClimbRules.npc_climb(site, p, 1.0)
		assert_lt(p.y - before.y, site.def.climb_speed + 0.001)
		steps += 1
	assert_almost_eq(float(steps), site.shape.crown_floor() / site.def.climb_speed, 2.0, "at the tree's pace")
	assert_almost_eq(p.y, site.crown_point().y, 0.01, "out on the crown floor")
	assert_true(site.in_crown(p + Vector3.UP * 0.5), "in the crown")


func test_a_nest_up_a_tree_is_harder_to_raid_off_screen() -> void:
	var raid := RaidRules.party_power([&"footman", &"footman", &"footman", &"footman", &"footman"] as Array[StringName])
	var mate := RaidRules.mate_power(DragonDef.load_by_id(&"fire"), 1792.0 / ((DragonDef.load_by_id(&"fire").bite_damage + DragonDef.load_by_id(&"fire").claw_damage) * 0.5 / StrikeTurn.PAUSE))
	var ground := RaidRules.settle(5, raid, mate, mate.x, 1)
	var tree := RaidRules.settle(5, raid, mate, mate.x, 1, true)
	assert_true(ground["raiders_win"], "five footmen beat a fire mate on the ground")
	assert_false(tree["raiders_win"], "but not up a tree")

extends GutTest
## HumanDef content, FaunaDef.find, the biped meshes and BipedPose's walk
## and attack swings. See docs/design/humans.md.


func _humans() -> Array[HumanDef]:
	var out: Array[HumanDef] = []
	out.assign(ContentRegistry.all("humans"))
	return out


func test_content_has_footman_and_archer() -> void:
	assert_not_null(HumanDef.by_id(&"footman"))
	assert_not_null(HumanDef.by_id(&"archer"))
	for h in _humans():
		assert_eq(h.problems(), PackedStringArray(), "%s has no problems" % h.id)
		assert_eq(h.behaviour, FaunaDef.HUMAN)
		assert_eq(h.body, FaunaDef.BIPED)
		assert_true(h.habitats.is_empty(), "%s never spawns wild" % h.id)
		assert_between(h.height, 1.5, 2.0, "%s is human-sized" % h.id)
	assert_eq(ContentRegistry.problems(), PackedStringArray(), "the registry finds no problems")


func test_garrison_roles_are_humans() -> void:
	for c: CastleDef in ContentRegistry.all("castles"):
		for role: Variant in c.garrison:
			assert_not_null(HumanDef.by_id(StringName(str(role))), "%s: role %s" % [c.id, role])


func test_a_castle_has_horses_for_its_mounted_men_and_spare() -> void:
	for c: CastleDef in ContentRegistry.all("castles"):
		var mounted := 0
		for role: Variant in c.garrison:
			if HumanDef.by_id(StringName(str(role))).mounted:
				mounted += int(c.garrison[role])
		assert_gt(c.stable, mounted, "%s: %d mounted, %d horses" % [c.id, mounted, c.stable])


## Phase 19: a knight is far tougher than a footman, through ratios only.
func test_knight_content() -> void:
	var k := HumanDef.by_id(&"knight")
	var f := HumanDef.by_id(&"footman")
	assert_not_null(k)
	assert_true(k.mounted and k.plate and k.shield)
	assert_eq(k.weapon, &"lance")
	assert_eq(k.helmet, &"great")
	assert_gt(k.max_health, f.max_health * 3.0, "much more health")
	# An adult's bite (25) and fire (20 per s): about half and under a quarter.
	assert_between(k.damage_taken(25.0), 9.0, 13.0, "a bite")
	assert_between(k.damage_taken(20.0, true), 3.0, 6.0, "a second of fire")
	assert_gt(f.damage_taken(20.0, true), k.damage_taken(20.0, true) * 3.0, "fire hurts a footman far more")
	assert_gt(k.morale, 0.8, "a knight hardly ever runs")
	assert_gt(k.xp_factor, 1.0, "worth more than its mass says")
	for id: StringName in [&"footman", &"archer", &"rider", &"horse_archer"]:
		assert_gt(k.regrow_rank, HumanDef.by_id(id).regrow_rank, "knights regrow after %s" % id)
	assert_eq(CastleDef.by_id(&"fort").garrison.get(&"knight", 0), 1, "a fort keeps one knight")
	assert_eq(CastleDef.by_id(&"castle").garrison.get(&"knight", 0), 2, "a castle two")


func test_a_lance_needs_a_horse() -> void:
	var h := HumanDef.new()
	h.id = &"bad"
	h.weapon = &"lance"
	h.foot_weapon = &"sword"
	h.foot_damage = 10.0
	h.foot_range = 1.2
	assert_eq(h.problems().size(), 1)
	h.mounted = true
	assert_eq(h.problems(), PackedStringArray())


func test_plate_great_helm_and_lance_meshes() -> void:
	var k := HumanDef.by_id(&"knight")
	var m := CreatureMeshBuilder.build(k)
	var plain := k.duplicate() as HumanDef
	plain.id = &"plain_knight"
	plain.plate = false
	plain.helmet = &"none"
	plain.weapon = &"sword"
	plain.mounted = false
	var p := CreatureMeshBuilder.build(plain)
	var body: AABB = (m["body"] as ArrayMesh).get_aabb()
	var plain_body: AABB = (p["body"] as ArrayMesh).get_aabb()
	assert_gt(body.size.x, plain_body.size.x, "pauldrons widen the shoulders")
	assert_lt(body.position.y, plain_body.position.y - 0.05, "the tabard hangs below the hips")
	var arm: AABB = (m["arm_r"] as ArrayMesh).get_aabb()
	assert_gt(-arm.position.z, 2.6, "the lance reaches far forward (%.2f)" % -arm.position.z)
	assert_gt(arm.end.z, 0.5, "and its butt behind the hand")


func test_find_looks_in_animals_and_humans() -> void:
	assert_eq(FaunaDef.find(&"deer"), ContentRegistry.get_def("fauna", &"deer"))
	assert_eq(FaunaDef.find(&"footman"), HumanDef.by_id(&"footman"))
	assert_null(FaunaDef.find(&"nobody"))


func test_problems_catch_bad_numbers() -> void:
	var h := HumanDef.new()
	h.id = &"bad"
	assert_eq(h.problems(), PackedStringArray(), "the defaults are fine")
	h.weapon = &"banana"
	h.habitats = {&"plains": 1.0}
	h.run_speed = 0.5
	assert_eq(h.problems().size(), 3)


func test_armour_and_breath_resist_are_ratios() -> void:
	var h := HumanDef.new()
	h.armour = 0.2
	h.breath_resist = 0.5
	assert_almost_eq(h.damage_taken(10.0), 8.0, 0.001)
	assert_almost_eq(h.damage_taken(10.0, true), 4.0, 0.001)


func test_biped_meshes() -> void:
	for h in _humans():
		var m := CreatureMeshBuilder.build(h)
		for key in ["body", "leg", "arm_l", "arm_r"]:
			assert_true(m[key] is ArrayMesh and (m[key] as ArrayMesh).get_surface_count() == 1, "%s: %s" % [h.id, key])
		assert_eq((m["hips"] as Array).size(), 2)
		assert_eq((m["shoulders"] as Array).size(), 2)
		var body: AABB = (m["body"] as ArrayMesh).get_aabb()
		assert_almost_eq(body.end.y, h.height, 0.12, "%s: as tall as its height" % h.id)
		var leg: AABB = (m["leg"] as ArrayMesh).get_aabb()
		assert_almost_eq(-leg.position.y, h.leg_length, 0.02, "%s: the leg reaches the ground" % h.id)
		assert_eq(m.has("bow"), h.weapon == &"bow", "%s: a bow is its own mesh" % h.id)
		var right: Vector3 = m["shoulders"][1]
		assert_gt(right.x, 0.0, "the right shoulder is on +x")


func test_standing_still_is_at_rest() -> void:
	var p := BipedPose.at(1.3, 0.0, 1.4, 0.0, false)
	for v in [p.leg_l, p.leg_r, p.arm_l, p.arm_r, p.lean, p.twist]:
		assert_almost_eq(v, 0.0, 0.0001)


func test_walking_swings_legs_and_arms_against_each_other() -> void:
	var p := BipedPose.at(PI * 0.5, 1.4, 1.4, 0.0, false)
	assert_gt(p.leg_l, 0.3, "the left leg forward")
	assert_almost_eq(p.leg_r, -p.leg_l, 0.0001, "the right leg back")
	assert_lt(p.arm_l, 0.0, "the left arm back, against the left leg")
	assert_gt(p.arm_r, 0.0)
	var run := BipedPose.at(PI * 0.5, 5.5, 1.4, 0.0, false)
	assert_gt(run.leg_l, p.leg_l, "running swings wider")
	assert_lt(run.lean, 0.0, "and leans forward")


func test_a_swing_winds_up_strikes_fast_and_recovers() -> void:
	var up := BipedPose.at(0.0, 0.0, 1.4, BipedPose.WIND, true)
	assert_almost_eq(up.arm_r, BipedPose.SWING_UP, 0.01, "over the shoulder at the end of the wind-up")
	var hit := BipedPose.at(0.0, 0.0, 1.4, BipedPose.WIND + BipedPose.STRIKE - 0.001, true)
	assert_lt(hit.arm_r, 0.7, "struck down")
	var wind_rate := BipedPose.SWING_UP / BipedPose.WIND
	var strike_rate := (BipedPose.SWING_UP - BipedPose.SWING_DOWN) / BipedPose.STRIKE
	assert_gt(strike_rate, wind_rate * 2.0, "the strike is much faster than the wind-up")
	var end := BipedPose.at(0.0, 0.0, 1.4, 0.999, true)
	assert_almost_eq(end.arm_r, 0.0, 0.02, "back at rest")
	var stance := BipedPose.at(0.0, 0.0, 1.4, 0.2, true, &"sword", true)
	assert_gt(stance.leg_l, 0.0, "feet planted apart")
	assert_almost_eq(stance.arm_l, BipedPose.SHIELD_UP, 0.001, "the shield raised")


func test_a_spear_thrusts_forward() -> void:
	var drawn := BipedPose.at(0.0, 0.0, 1.4, BipedPose.WIND, true, &"spear")
	var thrust := BipedPose.at(0.0, 0.0, 1.4, BipedPose.WIND + BipedPose.STRIKE - 0.001, true, &"spear")
	assert_lt(drawn.reach_r, 0.0, "drawn back")
	assert_gt(thrust.reach_r, 0.2, "pushed forward")
	assert_gt(thrust.arm_r, drawn.arm_r)

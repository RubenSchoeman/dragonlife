extends GutTest
## TailRules / CombatRules.tail_hits: the tail sweep's arc and reach
## (docs/design/tail_sweep.md).

var def: DragonDef


func before_each() -> void:
	def = DragonDef.new()


func test_hips_are_behind_the_middle() -> void:
	var hips := TailRules.hips(def, Vector3.ZERO, 0.0)
	assert_almost_eq(hips.z, def.body_length * 0.5, 0.001, "half a body back (forward is -Z)")
	assert_almost_eq(hips.y, def.leg_length + def.body_radius, 0.001, "at the body's height")
	var turned := TailRules.hips(def, Vector3.ZERO, PI * 0.5)
	assert_almost_eq(turned.x, def.body_length * 0.5, 0.001, "facing -X, the hips are toward +X")


func test_hits_behind_and_beside_not_in_front() -> void:
	var hips := TailRules.hips(def, Vector3.ZERO, 0.0)
	var r := 0.4
	assert_true(CombatRules.tail_hits(def, hips, 0.0, hips + Vector3(0, 0, 3), r), "straight behind")
	assert_true(CombatRules.tail_hits(def, hips, 0.0, hips + Vector3(3, 0, 0), r), "to the right")
	assert_true(CombatRules.tail_hits(def, hips, 0.0, hips + Vector3(-3, 0, 0), r), "to the left")
	assert_true(CombatRules.tail_hits(def, hips, 0.0, hips + Vector3(2.5, 0, -1.0), r), "a little ahead of the side")
	assert_false(CombatRules.tail_hits(def, hips, 0.0, hips + Vector3(0, 0, -3), r), "not straight ahead")
	assert_false(CombatRules.tail_hits(def, hips, 0.0, hips + Vector3(0.8, 0, -3), r), "nor in the cone in front")


func test_reach() -> void:
	var hips := TailRules.hips(def, Vector3.ZERO, 0.0)
	assert_true(CombatRules.tail_hits(def, hips, 0.0, hips + Vector3(0, 0, def.tail_reach + 0.3), 0.4), "the body's edge in reach counts")
	assert_false(CombatRules.tail_hits(def, hips, 0.0, hips + Vector3(0, 0, def.tail_reach + 1.0), 0.4), "out of reach")
	assert_true(CombatRules.tail_hits(def, hips, 0.0, hips + Vector3(0, 0, def.tail_reach + 1.0), 0.4, 0.8), "a remote player's slack")
	assert_true(CombatRules.tail_hits(def, hips, 0.0, hips + Vector3(0.1, -1.0, -0.2), 0.3), "right under the hips, whatever the bearing")


func test_turned() -> void:
	var yaw := PI * 0.5  # facing -X: behind is +X
	var hips := TailRules.hips(def, Vector3.ZERO, yaw)
	assert_true(CombatRules.tail_hits(def, hips, yaw, hips + Vector3(3, 0, 0), 0.4))
	assert_false(CombatRules.tail_hits(def, hips, yaw, hips + Vector3(-3, 0, 0), 0.4))


func test_species_numbers() -> void:
	var earth := ContentRegistry.get_def("dragons", &"earth") as DragonDef
	var water := ContentRegistry.get_def("dragons", &"water") as DragonDef
	var fire := ContentRegistry.get_def("dragons", &"fire") as DragonDef
	assert_gt(earth.tail_damage, fire.tail_damage, "earth's club tail hits harder")
	assert_gt(earth.tail_knock, fire.tail_knock)
	assert_gt(water.tail_reach, fire.tail_reach, "water's long tail reaches further")


func test_reach_and_damage_grow_with_the_stage() -> void:
	var adult := GrowthRules.adult()
	for stage: GrowthStageDef in GrowthRules.stages():
		if stage.size < adult.size:
			var young := GrowthRules.grown_def(def, stage)
			assert_lt(young.tail_reach, def.tail_reach, "%s: a shorter sweep" % stage.id)
			assert_lt(young.tail_damage, def.tail_damage, "%s: a weaker one" % stage.id)
			return
	fail_test("no stage smaller than the adult")

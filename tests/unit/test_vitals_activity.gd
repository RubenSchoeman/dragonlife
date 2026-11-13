extends GutTest

var def := DragonDef.new()


func test_ground_speeds() -> void:
	assert_eq(VitalsActivity.of(def, DragonMode.GROUND, false, 0.0), VitalsActivity.REST)
	assert_eq(VitalsActivity.of(def, DragonMode.GROUND, false, def.walk_speed), VitalsActivity.WALK)
	assert_eq(VitalsActivity.of(def, DragonMode.GROUND, false, def.run_speed), VitalsActivity.RUN)


func test_air() -> void:
	assert_eq(VitalsActivity.of(def, DragonMode.AIR, false, def.dive_speed), VitalsActivity.GLIDE, "diving is free")
	assert_eq(VitalsActivity.of(def, DragonMode.AIR, true, def.flap_speed), VitalsActivity.FLAP)
	assert_eq(VitalsActivity.of(def, DragonMode.AIR, true, def.flap_sprint_speed), VitalsActivity.FLAP_SPRINT)


func test_swim() -> void:
	assert_eq(VitalsActivity.of(def, DragonMode.SWIM, false, def.swim_speed), VitalsActivity.SWIM)
	assert_eq(VitalsActivity.of(def, DragonMode.SWIM, false, def.swim_sprint_speed), VitalsActivity.SWIM_SPRINT)


func test_costs() -> void:
	assert_eq(VitalsActivity.stamina_cost(def, VitalsActivity.GLIDE), 0.0)
	assert_eq(VitalsActivity.stamina_cost(def, VitalsActivity.WALK), 0.0)
	assert_gt(VitalsActivity.stamina_cost(def, VitalsActivity.FLAP_SPRINT), VitalsActivity.stamina_cost(def, VitalsActivity.FLAP))
	assert_eq(VitalsActivity.DRAIN.size(), VitalsActivity.NAMES.size())

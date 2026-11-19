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


func test_a_human() -> void:
	var h := HumanPlayerDef.default_def()
	assert_eq(VitalsActivity.of_human(h, DragonMode.GROUND, 0.0), VitalsActivity.REST)
	assert_eq(VitalsActivity.of_human(h, DragonMode.GROUND, h.walk_speed), VitalsActivity.WALK)
	assert_eq(VitalsActivity.of_human(h, DragonMode.GROUND, h.run_speed), VitalsActivity.RUN)
	assert_eq(VitalsActivity.of_human(h, DragonMode.AIR, h.run_speed), VitalsActivity.WALK, "a jump is no flap")
	assert_eq(VitalsActivity.of_human(h, DragonMode.SWIM, h.swim_speed), VitalsActivity.SWIM)
	assert_eq(VitalsActivity.of_human(h, DragonMode.SWIM, h.swim_sprint_speed), VitalsActivity.SWIM_SPRINT)
	assert_gt(VitalsActivity.stamina_cost(h, VitalsActivity.SWIM), 0.0, "a human tires swimming")
	assert_eq(VitalsActivity.stamina_cost(def, VitalsActivity.SWIM), 0.0, "a dragon does not")
	assert_gt(VitalsActivity.stamina_cost(h, VitalsActivity.RUN), 0.0)


func test_a_human_vitals_and_landings() -> void:
	var h := HumanPlayerDef.default_def()
	var v := Vitals.new(h)
	assert_almost_eq(v.health.max_value, h.max_health, 0.0001, "Vitals takes any BodyDef")
	var ratios := WorldSettings.new()
	for i in 600:
		v.step(VitalsActivity.RUN, ratios, 1.0 / 60.0)
	assert_lt(v.stamina.value, v.stamina.max_value - 50.0, "running tires it")
	assert_almost_eq(Vitals.impact_speed(h, Vector3(h.run_speed, -3.0, 0.0)), 3.0, 0.001, "a run is a safe forward speed")
	assert_almost_eq(Vitals.impact_speed(def, Vector3(def.glide_speed + 2.0, -3.0, 0.0)), 4.0, 0.001, "a dragon's glide is")
	assert_eq(Vitals.fall_damage(h, h.fall_damage_speed), 0.0)
	assert_almost_eq(Vitals.fall_damage(h, h.fall_lethal_speed), h.max_health, 0.001)

extends GutTest
## CombatRules: bite reach, claw arc, carrying; DragonMotion cling and load.


func _def() -> DragonDef:
	return DragonDef.load_by_id(&"fire")


func test_bite_reach_counts_the_body_radius() -> void:
	var def := _def()
	assert_true(CombatRules.bite_reaches(def, Vector3.ZERO, Vector3(def.bite_reach + 0.4, 0, 0), 0.5))
	assert_false(CombatRules.bite_reaches(def, Vector3.ZERO, Vector3(def.bite_reach + 0.6, 0, 0), 0.5))
	assert_true(CombatRules.bite_reaches(def, Vector3.ZERO, Vector3(def.bite_reach + 0.6, 0, 0), 0.5, 1.0), "slack for remote dragons")


func test_claw_hits_in_front_only() -> void:
	var def := _def()
	# Yaw 0 faces -Z.
	assert_true(CombatRules.claw_hits(def, Vector3.ZERO, 0.0, Vector3(0, 0, -2), 0.3))
	assert_true(CombatRules.claw_hits(def, Vector3.ZERO, 0.0, Vector3(1.5, 0, -1.5), 0.3), "45 degrees off is in the arc")
	assert_false(CombatRules.claw_hits(def, Vector3.ZERO, 0.0, Vector3(0, 0, 2), 0.3), "not behind")
	assert_false(CombatRules.claw_hits(def, Vector3.ZERO, 0.0, Vector3(0, 0, -def.claw_reach - 1.0), 0.3), "not out of reach")
	assert_true(CombatRules.claw_hits(def, Vector3.ZERO, PI * 0.5, Vector3(-2, 0, 0), 0.3), "turned left: hits on the left")


func test_carrying() -> void:
	var def := _def()
	assert_true(CombatRules.can_carry(def, def.carry_capacity))
	assert_false(CombatRules.can_carry(def, def.carry_capacity + 1.0))
	assert_eq(CombatRules.load_share(def, def.carry_capacity * 0.5), 0.5)
	assert_eq(CombatRules.load_share(def, def.carry_capacity * 5.0), 1.0)
	var deer := ContentRegistry.get_def("fauna", &"deer") as FaunaDef
	assert_true(CombatRules.can_carry(def, deer.mass_for(1.0)), "an adult dragon can carry a deer")


func test_corpse_mass_follows_its_animal() -> void:
	var item := FoodItem.new(1, FoodDef.load_by_id(&"meat"))
	item.fauna = &"deer"
	item.scale = 1.0
	assert_almost_eq(item.mass(), 80.0, 0.01)
	item.left = 0.5
	assert_almost_eq(item.mass(), 40.0, 0.01, "half eaten weighs half")


func test_cling_holds_until_bite_released() -> void:
	var m := DragonMotion.new(_def())
	m.mode = DragonMode.AIR
	m.velocity = Vector3(5, -3, 0)
	m.start_cling()
	var input := DragonInput.new()
	input.bite = true
	input.flap = true
	m.step(input, false, -10.0, 1.0 / 60.0)
	assert_eq(m.mode, DragonMode.CLING)
	assert_eq(m.velocity, Vector3.ZERO, "holds still")
	input.bite = false
	m.step(input, false, -10.0, 1.0 / 60.0)
	assert_eq(m.mode, DragonMode.AIR, "lets go into the air")
	m.start_cling()
	m.step(input, true, -10.0, 1.0 / 60.0)
	assert_eq(m.mode, DragonMode.GROUND, "lets go onto the ground")


func test_load_halves_flapping_power() -> void:
	var free := DragonMotion.new(_def())
	var loaded := DragonMotion.new(_def())
	loaded.load = 1.0
	var input := DragonInput.new()
	input.flap = true
	for m: DragonMotion in [free, loaded]:
		m.mode = DragonMode.AIR
		for i in 120:
			m.step(input, false, -10.0, 1.0 / 60.0)
	assert_almost_eq(loaded.velocity.y, free.velocity.y * 0.5, 0.1, "climbs half as fast with a full load")

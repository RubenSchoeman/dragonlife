extends GutTest
## CombatRules: bite reach, claw arc, carrying; DragonMotion load (and a climb with nothing to hold).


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


func test_cling_without_a_surface_lets_go() -> void:
	# The bite near a trunk starts a climb; with no surface beside it the
	# dragon lets go at once (climbing: tests/unit/test_dragon_climb.gd).
	var m := DragonMotion.new(_def())
	m.mode = DragonMode.AIR
	m.start_cling()
	m.step(DragonInput.new(), false, -10.0, 1.0 / 60.0)
	assert_eq(m.mode, DragonMode.AIR, "lets go into the air")
	m.start_cling()
	m._climb_cooldown = 0.0
	m.step(DragonInput.new(), true, -10.0, 1.0 / 60.0)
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


func test_a_dragon_is_hit_at_its_torso() -> void:
	var def := _def()
	var centre := CombatRules.dragon_centre(def, Vector3(10, 5, -3))
	assert_eq(centre, Vector3(10, 5 + def.leg_length + def.body_radius, -3))
	assert_almost_eq(CombatRules.dragon_radius(def), def.body_length * 0.5, 0.0001)
	var hatchling := GrowthRules.grown_def(def, GrowthRules.by_id(&"hatchling"))
	assert_lt(CombatRules.dragon_radius(hatchling), CombatRules.dragon_radius(def) * 0.5, "a hatchling is a small target")
	assert_lt(CombatRules.dragon_centre(hatchling, Vector3.ZERO).y, centre.y - 5.0, "and a low one")


func test_who_can_hurt_whom() -> void:
	# attacker is a player, target is a player, family, pvp
	assert_true(CombatRules.can_hurt(true, true, false, 1.0), "players hurt each other")
	assert_false(CombatRules.can_hurt(true, true, false, 0.0), "not with PvP off")
	assert_false(CombatRules.can_hurt(true, true, true, 1.0), "nor the two of a pair")
	assert_true(CombatRules.can_hurt(true, false, false, 0.0), "PvP off does not protect NPC dragons")
	assert_false(CombatRules.can_hurt(true, false, true, 1.0), "a player cannot hurt its own mother")
	assert_false(CombatRules.can_hurt(false, true, true, 1.0), "nor a mother her own young (her claw strikes all in its arc)")
	assert_true(CombatRules.can_hurt(false, false, false, 1.0), "NPC dragons hurt each other")
	assert_true(CombatRules.can_hurt(false, true, false, 0.0), "NPC dragons hurt players whatever PvP says")


func test_damage_ratios_between_dragons() -> void:
	var s := WorldSettings.new()
	s.damage_dealt = 0.8
	s.pvp = 0.5
	assert_almost_eq(CombatRules.dealt_ratio(true, true, s), 0.4, 0.0001, "player on player: damage_dealt x pvp")
	assert_almost_eq(CombatRules.dealt_ratio(true, false, s), 0.8, 0.0001, "player on an NPC dragon: damage_dealt")
	assert_almost_eq(CombatRules.dealt_ratio(false, true, s), 1.0, 0.0001, "an NPC dragon's damage is plain")
	assert_almost_eq(CombatRules.dealt_ratio(false, false, s), 1.0, 0.0001)


func test_the_head_rises_to_bite_a_dragon() -> void:
	var def := _def()
	var mouth := FeedRules.mouth(def, Vector3.ZERO, 0.0)
	var top := def.leg_length + def.body_radius * 2.0 + def.neck_length * 0.5
	assert_eq(CombatRules.bite_point(def, Vector3.ZERO, mouth, Vector3(0, -3, -5)), mouth, "not below the lowered mouth")
	assert_almost_eq(CombatRules.bite_point(def, Vector3.ZERO, mouth, Vector3(0, 2.0, -5)).y, 2.0, 0.0001, "level with a target in the neck's range")
	assert_almost_eq(CombatRules.bite_point(def, Vector3.ZERO, mouth, Vector3(0, 30.0, -5)).y, top, 0.0001, "no higher than the neck lifts the head")
	assert_eq(CombatRules.bite_point(def, Vector3.ZERO, mouth, Vector3(4, 2.0, -5)).x, mouth.x, "the mouth stays in front of the chest")


func test_aim_ray_runs_through_the_camera_orbit_point() -> void:
	var ray := CombatRules.aim_ray(Vector3(10, 0, 0), 1.0, 0.0, 0.0)
	assert_eq(ray[0], Vector3(10, DragonCamera.DRAGON_HEIGHT, 0), "from the orbit point above the dragon")
	assert_almost_eq(ray[1].y, sin(DragonCamera.REST_PITCH), 0.0001, "the camera at rest looks a little down")
	assert_lt(ray[1].z, 0.0, "yaw 0 looks along -Z")
	var small := CombatRules.aim_ray(Vector3.ZERO, 0.1, PI * 0.5, -DragonCamera.REST_PITCH)
	assert_almost_eq(small[0].y, DragonCamera.DRAGON_HEIGHT * 0.2, 0.0001, "a young dragon's orbit point is lower")
	assert_almost_eq(small[1].x, -1.0, 0.0001, "yaw +90 degrees looks along -X, level")


func test_aim_gap_prefers_what_the_dot_is_on() -> void:
	var ray: Array[Vector3] = [Vector3.ZERO, Vector3(0, 0, -1)]
	assert_eq(CombatRules.aim_gap(ray, Vector3(0.2, 0, -5), 0.5), 0.0, "the dot on the body")
	var left := CombatRules.aim_gap(ray, Vector3(-2, 0, -5), 0.5)
	var right := CombatRules.aim_gap(ray, Vector3(3, 0, -5), 0.5)
	assert_gt(left, 0.0)
	assert_lt(left, right, "the nearer the dot, the smaller the gap")
	assert_lt(CombatRules.aim_gap(ray, Vector3(3, 0, -5), 2.0), right, "a bigger body is easier to hit")
	assert_gt(CombatRules.aim_gap(ray, Vector3(0, 0, 5), 0.5), PI * 0.9, "behind is far off the dot")


func test_aim_tie_goes_to_the_smaller() -> void:
	# A loose part (radius 0) lying against a dead body (1.6): the dot on both.
	assert_true(CombatRules.aim_better(0.0, 0.0, 0.0, 1.6), "the part beats the body at gap 0")
	assert_false(CombatRules.aim_better(0.0, 1.6, 0.0, 0.0), "the body does not beat the part")
	assert_true(CombatRules.aim_better(0.00001, 0.0, 0.0, 1.6), "within the tie")
	assert_true(CombatRules.aim_better(0.1, 5.0, 0.2, 0.0), "nearer the dot still wins first")
	assert_false(CombatRules.aim_better(0.2, 0.0, 0.1, 5.0))
	assert_true(CombatRules.aim_better(0.5, 1.0, INF, INF), "anything beats nothing")

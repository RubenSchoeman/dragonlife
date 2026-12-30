extends GutTest
## Knights (Phase 19 task 2): the lance charge (KnightCharge: run-up, pass,
## one strike, wheel, re-charge, waiting under a flyer), the shield (a hit
## from the front is halved), the sword on foot, the couched pose and the
## sword arm mesh. See docs/design/humans.md, "Charge, shield and sword".


func _knight() -> HumanDef:
	return HumanDef.by_id(&"knight")


func _pair(sim: FaunaSim, pos: Vector3 = Vector3.ZERO) -> Array[Creature]:
	var horse := sim.spawn(FaunaDef.find(&"horse"), 1.0, pos)
	var rider := sim.spawn(_knight(), 1.0, pos, sim.new_group())
	sim.mount(rider, horse)
	return [rider, horse]


func _dragon(pos: Vector3, length: float = 2.4) -> Array[Dictionary]:
	return [{"id": 7, "position": pos, "length": length}]


## Runs `seconds` with the dragon at `pos`; returns the knight's strikes as
## [time, damage, distance from the dragon then].
func _run(sim: FaunaSim, rider: Creature, seconds: float, pos: Vector3) -> Array:
	var viewers: Array[Vector3] = [Vector3.ZERO]
	var strikes := []
	for i in roundi(seconds / 0.1):
		for e in sim.step(0.1, viewers, _dragon(pos), []):
			if e["type"] == "bite_dragon" and e["creature"] == rider:
				strikes.append([i * 0.1, float(e["damage"]), Vector2(rider.position.x - pos.x, rider.position.z - pos.z).length()])
	return strikes


func test_knight_charge_numbers() -> void:
	var k := _knight()
	assert_true(k.charges())
	assert_eq(k.problems(), PackedStringArray())
	assert_gt(k.charge_damage, k.bite_damage, "the charge is its big blow")
	assert_eq(k.held_weapon(true), &"lance")
	assert_eq(k.held_weapon(false), &"sword")
	assert_eq(k.strike_damage(false), k.foot_damage)
	assert_eq(k.strike_range(false), k.foot_range)
	assert_eq(k.strike_interval(true), k.attack_interval)
	var foot := HumanDef.by_id(&"footman")
	assert_false(foot.charges())
	assert_eq(foot.held_weapon(false), foot.weapon, "no foot weapon: the same one")
	assert_eq(foot.strike_damage(false), foot.bite_damage)
	assert_eq(foot.shield_factor(Vector3.FORWARD, Vector3.FORWARD), 1.0, "footmen do not block (yet)")


func test_problems_of_lance_and_shield() -> void:
	var k := _knight().duplicate() as HumanDef
	k.foot_weapon = &""
	assert_true(Array(k.problems()).any(func(p: String) -> bool: return p.contains("foot_weapon")))
	k = _knight().duplicate() as HumanDef
	k.foot_weapon = &"bow"
	assert_true(Array(k.problems()).any(func(p: String) -> bool: return p.contains("hand weapon")))
	k = _knight().duplicate() as HumanDef
	k.shield = false
	assert_true(Array(k.problems()).any(func(p: String) -> bool: return p.contains("needs a shield")))


func test_shield_blocks_from_the_front_only() -> void:
	var k := _knight()
	var fwd := Vector3.FORWARD
	assert_almost_eq(k.shield_factor(fwd, Vector3(0.0, 1.0, -5.0)), 1.0 - k.shield_block, 0.001, "straight ahead (and above)")
	assert_almost_eq(k.shield_factor(fwd, Vector3(-5.0, 0.0, -5.0)), 1.0 - k.shield_block, 0.001, "45° to the side")
	assert_eq(k.shield_factor(fwd, Vector3(-5.0, 0.0, 0.0)), 1.0, "from the side")
	assert_eq(k.shield_factor(fwd, Vector3(0.0, 0.0, 5.0)), 1.0, "from behind")
	assert_eq(k.shield_factor(fwd, Vector3.INF), 1.0, "from nowhere (a burn)")
	assert_eq(k.shield_factor(fwd, Vector3(0.0, 3.0, 0.0)), 1.0, "straight above")


func test_damage_from_the_front_is_halved() -> void:
	var sim := FaunaSim.new()
	var a := sim.spawn(_knight(), 1.0, Vector3.ZERO)
	var b := sim.spawn(_knight(), 1.0, Vector3(20.0, 0.0, 0.0))
	var front := a.position + a.forward() * 3.0
	var behind := b.position - b.forward() * 3.0
	sim.damage(a.id, 25.0, -7, false, front)
	sim.damage(b.id, 25.0, -7, false, behind)
	var full := _knight().damage_taken(25.0)
	assert_almost_eq(a.def.health_for(1.0) - a.health, full * 0.5, 0.01, "a bite from the front: armour then shield")
	assert_almost_eq(b.def.health_for(1.0) - b.health, full, 0.01, "from behind: armour only")
	sim.damage(b.id, 20.0, -7, true, b.position + b.forward() * 5.0)
	assert_almost_eq(b.def.health_for(1.0) - b.health, full + _knight().damage_taken(20.0, true) * 0.5, 0.01, "breath from the front too")


func test_charge_strikes_once_per_pass_and_comes_again() -> void:
	var sim := FaunaSim.new()
	var p := _pair(sim)
	var rider := p[0]
	var horse := p[1]
	var strikes := _run(sim, rider, 30.0, Vector3(0.0, 0.0, -60.0))
	assert_gte(strikes.size(), 2, "charges, wheels round and charges again (%s)" % [strikes])
	var gallop := horse.def.run_speed
	for s in strikes:
		assert_gte(s[1], _knight().charge_damage * _knight().charge_min_speed / gallop - 0.01, "struck at speed")
		assert_lte(s[1], _knight().charge_damage + 0.01)
	for i in range(1, strikes.size()):
		assert_gt(strikes[i][0] - strikes[i - 1][0], 3.0, "one strike a pass, then away and back")
	assert_true(rider.state == Creature.State.CHASE, "never stops to fight")


func test_close_dragon_rides_off_first() -> void:
	var sim := FaunaSim.new()
	var p := _pair(sim)
	var rider := p[0]
	var pos := Vector3(0.0, 0.0, -10.0)
	var viewers: Array[Vector3] = [Vector3.ZERO]
	var farthest := 0.0
	var struck := -1.0
	for i in 200:
		for e in sim.step(0.1, viewers, _dragon(pos), []):
			if e["type"] == "bite_dragon" and struck < 0.0:
				struck = i * 0.1
		if struck < 0.0:
			farthest = maxf(farthest, Vector2(rider.position.x - pos.x, rider.position.z - pos.z).length())
	assert_gt(struck, 0.0, "it charges in the end")
	assert_gte(farthest, _knight().charge_run_up - 1.0, "after riding off to %.0f m" % farthest)


func test_inside_turn_circle() -> void:
	var fwd := Vector3.FORWARD
	var r := 12.0 / KnightCharge.WHEEL_RATE
	# Dragon 0.5 r to the left, abeam: inside the circle it wheels on.
	assert_true(KnightCharge.inside_turn(Vector3.ZERO, fwd, 12.0, Vector3(-r * 0.5, 0.0, 0.0)))
	assert_true(KnightCharge.inside_turn(Vector3.ZERO, fwd, 12.0, Vector3(r * 0.9, 0.0, 0.0)), "either side")
	assert_false(KnightCharge.inside_turn(Vector3.ZERO, fwd, 12.0, Vector3(-r * 3.0, 0.0, 0.0)), "far off it turns to face it")
	assert_false(KnightCharge.inside_turn(Vector3.ZERO, fwd, 12.0, Vector3(0.0, 0.0, -5.0)), "ahead: it charges")
	assert_false(KnightCharge.inside_turn(Vector3.ZERO, fwd, 0.0, Vector3(-1.0, 0.0, 0.0)), "standing it turns on the spot")


func test_dragon_inside_the_wheel_is_charged_again() -> void:
	# As it starts to wheel after a pass, the dragon stands 10 m abeam on the
	# side it turns to: inside its turn circle. It used to circle it for
	# ever, never facing it; now it rides off and charges again.
	var sim := FaunaSim.new()
	var p := _pair(sim)
	var rider := p[0]
	var pos := Vector3(0.0, 0.0, -60.0)
	var viewers: Array[Vector3] = [Vector3.ZERO]
	for i in 200:
		sim.step(0.1, viewers, _dragon(pos), [])
		if rider.charge == KnightCharge.WHEEL:
			break
	assert_eq(rider.charge, KnightCharge.WHEEL, "a pass, then the wheel")
	var fwd := rider.forward()
	var to := Vector3(pos.x - rider.position.x, 0.0, pos.z - rider.position.z)
	var turn_side := signf(fwd.signed_angle_to(to, Vector3.UP))
	pos = rider.position + fwd.rotated(Vector3.UP, turn_side * PI / 2.0) * 10.0
	pos.y = 0.0
	var strikes := _run(sim, rider, 30.0, pos)
	assert_gte(strikes.size(), 1, "it charges the dragon again (%s)" % [strikes])


func test_strike_needs_speed_and_the_dragon_ahead() -> void:
	var sim := FaunaSim.new()
	var p := _pair(sim)
	var rider := p[0]
	rider.charge = KnightCharge.CHARGE
	var ahead := rider.position + rider.forward() * 4.0
	ahead.y = 0.0
	rider.speed = 14.0
	assert_true(KnightCharge.hits(rider, ahead, 2.4))
	rider.speed = 5.0
	assert_false(KnightCharge.hits(rider, ahead, 2.4), "too slow")
	rider.speed = 14.0
	var behind := rider.position - rider.forward() * 4.0
	behind.y = 0.0
	assert_false(KnightCharge.hits(rider, behind, 2.4), "behind it")
	rider.charge = KnightCharge.PASS
	assert_false(KnightCharge.hits(rider, ahead, 2.4), "not twice in one pass")
	assert_almost_eq(KnightCharge.strike_damage(_knight(), 7.5, 15.0), _knight().charge_damage * 0.5, 0.001)


func test_a_flyer_over_the_lance_is_not_charged() -> void:
	var sim := FaunaSim.new()
	var p := _pair(sim)
	var rider := p[0]
	var horse := p[1]
	var strikes := _run(sim, rider, 15.0, Vector3(0.0, 12.0, -30.0))
	assert_eq(strikes.size(), 0, "no strike")
	assert_eq(rider.charge, KnightCharge.RUN_UP, "it waits")
	assert_lt(Vector2(rider.position.x, rider.position.z).distance_to(Vector2(0.0, -30.0)), KnightCharge.UNDER + 3.0, "below it")
	assert_lt(horse.speed, horse.def.run_speed * MountRules.CANTER + 0.5, "no gallop")


func test_unhorsed_knight_fights_with_the_sword() -> void:
	var sim := FaunaSim.new()
	var p := _pair(sim)
	var rider := p[0]
	assert_true(sim.damage(p[1].id, 1.0e6, -7))
	var strikes := _run(sim, rider, 12.0, Vector3(0.0, 0.0, -6.0))
	assert_gt(strikes.size(), 2, "it walks up and swings")
	for s in strikes:
		assert_almost_eq(s[1], _knight().foot_damage * rider.scale, 0.01, "the sword's damage")
	assert_eq(rider.charge, KnightCharge.NONE)
	assert_almost_eq(strikes[1][0] - strikes[0][0], _knight().foot_interval, 0.11, "the sword's pace")


func test_couched_lance_pose_and_sword_arm() -> void:
	var carry := BipedPose.riding(0.0, 0.5, 0.0, false, &"lance", true)
	assert_almost_eq(carry.arm_r, BipedPose.LANCE_CARRY, 0.001, "carried tipped up")
	var couched := BipedPose.riding(0.0, 1.0, 0.0, false, &"lance", true, false, true)
	assert_almost_eq(couched.arm_r, BipedPose.LANCE_COUCH, 0.001, "level for the charge")
	assert_almost_eq(couched.arm_l, BipedPose.SHIELD_UP, 0.001, "shield up")
	assert_lt(couched.lean, carry.lean, "leaning in")
	var m := CreatureMeshBuilder.build(_knight())
	assert_true(m.has("arm_r_foot"), "a sword arm for on foot")
	assert_false(CreatureMeshBuilder.build(HumanDef.by_id(&"footman")).has("arm_r_foot"))

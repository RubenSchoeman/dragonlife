extends GutTest
## Mounted humans (Phase 18 task 3): MountRules and the rider/horse pair in
## FaunaSim (the horse carries the rider and goes where it wants; the rider
## dies → the horse goes wild; the horse dies → the rider is on foot), the
## riding pose and the wire flag. See docs/design/horses.md, "Mounted humans".


func _horse_def() -> FaunaDef:
	return FaunaDef.find(&"horse")


func _pair(sim: FaunaSim, pos: Vector3 = Vector3.ZERO, role: StringName = &"footman") -> Array[Creature]:
	var horse := sim.spawn(_horse_def(), 1.0, pos)
	var rider := sim.spawn(HumanDef.by_id(role), 1.0, pos, sim.new_group())
	sim.mount(rider, horse)
	return [rider, horse]


func _dragon(pos: Vector3, length: float = 2.4) -> Array[Dictionary]:
	return [{"id": 7, "position": pos, "length": length}]


func _run(sim: FaunaSim, seconds: float, dragons: Array[Dictionary] = []) -> void:
	var viewers: Array[Vector3] = [Vector3.ZERO]
	for i in roundi(seconds / 0.1):
		sim.step(0.1, viewers, dragons, [])


func test_mount_links_both_and_seats_the_rider() -> void:
	var sim := FaunaSim.new()
	var p := _pair(sim, Vector3(3.0, 0.0, 4.0))
	var rider := p[0]
	var horse := p[1]
	assert_eq(rider.mount_id, horse.id)
	assert_eq(horse.mount_id, rider.id)
	assert_true(MountRules.is_rider(rider))
	assert_true(MountRules.is_ridden(horse))
	assert_almost_eq(rider.position.y, horse.def.height * MountRules.SADDLE, 0.01, "in the saddle")
	assert_almost_eq(Vector2(rider.position.x, rider.position.z).distance_to(Vector2(3.0, 4.0)), 0.0, 0.001)
	assert_string_contains(rider.describe(), "riding #%d" % horse.id)


func test_horse_speed_from_the_riders_wish() -> void:
	var sim := FaunaSim.new()
	var p := _pair(sim)
	var rider := p[0]
	var horse := p[1]
	rider.want_speed = 0.0
	assert_eq(MountRules.horse_speed(rider, horse), 0.0, "stands")
	rider.want_speed = rider.def.walk_speed
	assert_almost_eq(MountRules.horse_speed(rider, horse), horse.def.walk_speed, 0.001, "a walk is a walk")
	rider.want_speed = rider.def.run_speed
	assert_almost_eq(MountRules.horse_speed(rider, horse), horse.def.run_speed, 0.001, "a run is a gallop")
	assert_lt(MountRules.horse_speed(rider, horse, 2.0), horse.def.run_speed * 0.5, "slows closing in")
	assert_gte(MountRules.horse_speed(rider, horse, 0.0), horse.def.run_speed * MountRules.CLOSE_MIN - 0.001)


func test_a_rider_chases_at_a_gallop() -> void:
	var sim := FaunaSim.new()
	var p := _pair(sim)
	var rider := p[0]
	var horse := p[1]
	# A dragon 60 m off: alert, then the chase.
	_run(sim, 3.0, _dragon(Vector3(0.0, 0.0, -60.0)))
	assert_eq(rider.state, Creature.State.CHASE, "it chases")
	assert_gt(horse.speed, rider.def.run_speed * 1.5, "the horse gallops (%.1f m/s)" % horse.speed)
	assert_lt(horse.position.z, -10.0, "toward the dragon")
	assert_almost_eq(rider.position.x, horse.position.x, 0.001, "the rider stays on it")
	assert_almost_eq(rider.position.z, horse.position.z, 0.001)
	assert_almost_eq(rider.position.y, horse.position.y + horse.def.height * MountRules.SADDLE, 0.01)
	assert_almost_eq(rider.yaw, horse.yaw, 0.001)


func test_a_rider_strikes_down_from_the_saddle() -> void:
	var sim := FaunaSim.new()
	var p := _pair(sim)
	var rider := p[0]
	var horse := p[1]
	var events: Array[Dictionary] = []
	var viewers: Array[Vector3] = [Vector3.ZERO]
	for i in 200:
		events.append_array(sim.step(0.1, viewers, _dragon(Vector3(0.0, 0.0, -25.0)), []))
	var bites := events.filter(func(e: Dictionary) -> bool: return e["type"] == "bite_dragon")
	assert_gt(bites.size(), 0, "it reaches the dragon and strikes")
	assert_true(horse.is_alive())
	assert_true(HumanBrain.in_reach(rider, rider.def.attack_range + 1.2 + 1.0, -1.7, 2.4), "farther and lower than on foot")
	rider.mount_id = 0
	assert_false(HumanBrain.in_reach(rider, rider.def.attack_range + 1.2 + 1.0, -1.7, 2.4))


func test_rider_dies_horse_goes_wild() -> void:
	var sim := FaunaSim.new()
	var p := _pair(sim)
	var rider := p[0]
	var horse := p[1]
	horse.castle = &"0_0"
	var group := horse.group
	assert_true(sim.damage(rider.id, 1.0e6, -7))
	assert_eq(horse.mount_id, 0)
	assert_eq(horse.castle, &"", "no castle's any more")
	assert_ne(horse.group, group, "a herd of its own")
	assert_eq(horse.state, Creature.State.FLEE, "it bolts")
	# With the dragon near it keeps running from it, as a wild horse does.
	var start := horse.position
	_run(sim, 3.0, _dragon(Vector3(0.0, 0.0, 15.0)))
	assert_eq(horse.state, Creature.State.FLEE)
	assert_gt(horse.position.distance_to(start), 20.0, "ran %.0f m" % horse.position.distance_to(start))


func test_horse_dies_rider_fights_on_foot() -> void:
	var sim := FaunaSim.new()
	var p := _pair(sim)
	var rider := p[0]
	var horse := p[1]
	assert_true(sim.damage(horse.id, 1.0e6, -7))
	assert_eq(rider.mount_id, 0)
	assert_almost_eq(rider.position.y, 0.0, 0.001, "dropped to the ground")
	_run(sim, 4.0, _dragon(Vector3(0.0, 0.0, -30.0)))
	assert_eq(rider.state, Creature.State.CHASE, "and goes on fighting")
	assert_gt(rider.speed, 0.0)
	assert_lte(rider.speed, rider.def.run_speed * 1.31, "at a man's pace")


func test_removed_or_held_partner_breaks_the_link() -> void:
	var sim := FaunaSim.new()
	var p := _pair(sim)
	sim.remove(p[0].id)
	assert_eq(p[1].mount_id, 0, "a folded rider frees the horse")
	var q := _pair(sim, Vector3(20.0, 0.0, 0.0))
	q[0].state = Creature.State.HELD
	_run(sim, 0.3)
	assert_eq(q[1].mount_id, 0, "a rider snatched off it frees the horse")
	assert_false(MountRules.is_ridden(q[1]), "and it is wild (no dragon near: it calms down)")


func test_ridden_horse_has_no_mind_of_its_own() -> void:
	var sim := FaunaSim.new()
	var p := _pair(sim)
	var horse := p[1]
	# A dragon at 40 m would send a wild horse running away; ridden, it
	# goes the rider's way (toward it).
	_run(sim, 3.0, _dragon(Vector3(0.0, 0.0, -40.0)))
	assert_lt(horse.position.z, -5.0)
	assert_eq(horse.spooked_by, Vector3.INF)


func test_riding_pose_and_wire_flag() -> void:
	var pose := BipedPose.riding(0.0, 0.0, 0.0, false)
	assert_almost_eq(pose.leg_l, BipedPose.RIDE_LEGS, 0.001)
	assert_almost_eq(pose.spread, BipedPose.RIDE_SPREAD, 0.001, "legs round the barrel")
	var fast := BipedPose.riding(0.0, 1.0, 0.0, false)
	assert_lt(fast.lean, -0.2, "leans into the gallop")
	var shot := BipedPose.riding(0.0, 0.0, 0.2, true, &"bow", false, true)
	assert_almost_eq(shot.arm_r, BipedPose.BOW_ARM, 0.001, "shoots from the saddle")
	assert_almost_eq(BipedPose.at(0.0, 0.0, 1.4, 0.0, false).spread, 0.0, 0.001, "not on foot")
	var sim := FaunaSim.new()
	var p := _pair(sim)
	var states: Array[CreatureState] = [CreatureState.capture(p[0]), CreatureState.capture(p[1])]
	var back := CreatureState.unpack_all(CreatureState.pack_all(states))
	assert_true(back[0].riding, "the rider is sent as riding")
	assert_false(back[1].riding, "the horse is not")


func test_a_thrown_rider_lands_hurt_and_knocked_down_and_the_horse_bolts() -> void:
	var sim := FaunaSim.new()
	var pair := _pair(sim, Vector3(10, 0, 0), &"knight")
	var rider := pair[0]
	var horse := pair[1]
	horse.speed = 12.0
	var full := rider.health
	assert_true(sim.throw_rider(rider, 2.0))
	assert_eq(rider.mount_id, 0, "off")
	assert_eq(horse.mount_id, 0)
	assert_eq(horse.state, Creature.State.FLEE, "the horse bolts")
	assert_true(rider.effects.is_down(), "knocked down")
	assert_almost_eq(rider.position.y, 0.0, 0.01, "on the ground")
	var lost := full - rider.health
	assert_true(lost > 0.0 and lost <= MountRules.thrown_damage(rider, 12.0) + 0.01, "hurt by the fall (its armour takes some: %.1f)" % lost)
	assert_almost_eq(MountRules.thrown_damage(rider, 12.0), rider.def.health_for(rider.scale) * MountRules.THROWN_HURT * 2.0, 0.01, "twice at a gallop")
	assert_false(sim.throw_rider(rider, 2.0), "a rider on foot cannot be thrown")


func test_a_knocked_down_creature_lies_still_and_does_not_strike() -> void:
	var sim := FaunaSim.new()
	var pair := _pair(sim, Vector3(10, 0, 0))
	var rider := pair[0]
	sim.throw_rider(rider, 1.5)
	var at := rider.position
	var health := rider.health
	var events: Array[Dictionary] = []
	var viewers: Array[Vector3] = [Vector3.ZERO]
	for i in 10:
		events.append_array(sim.step(0.1, viewers, _dragon(Vector3(11.5, 0, 0)), []))
	assert_true(rider.position.distance_to(at) < 0.01, "lies still")
	assert_true(events.filter(func(e: Dictionary) -> bool: return e["type"] == "bite_dragon").is_empty(), "no strikes while down")
	assert_eq(rider.health, health)
	for i in 20:
		events.append_array(sim.step(0.1, viewers, _dragon(Vector3(11.5, 0, 0)), []))
	assert_false(rider.effects.is_down(), "up again")
	assert_gt(events.filter(func(e: Dictionary) -> bool: return e["type"] == "bite_dragon").size(), 0, "and then it strikes")

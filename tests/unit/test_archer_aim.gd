extends GutTest
## ArcherAim (range, lead, spread), archers in HumanBrain (shoot, knife,
## wait on a wall), their shots in FaunaSim and the bow pose. See
## docs/design/siege.md, "Archer aim".


func _arrow() -> AbilityDef:
	return AbilityDef.load_by_id(&"arrow")


func _archer_def() -> HumanDef:
	return HumanDef.by_id(&"archer")


## Flies a shot until it comes down through `floor_y`; returns where.
func _fly(ab: AbilityDef, from: Vector3, v: Vector3, seconds: float) -> Vector3:
	var p := from
	var t := 0.0
	while t < seconds:
		var r := AbilityRules.projectile_step(ab, p, v, 0.01)
		p = r[0]
		v = r[1]
		t += 0.01
	return p


func _senses(c: Creature, dragon: Vector3, velocity: Vector3 = Vector3.ZERO) -> CreatureSenses:
	var s := CreatureSenses.new()
	s.dragon_pos = dragon
	s.dragon_centre = dragon + Vector3.UP
	s.dragon_velocity = velocity
	s.dragon_dist = dragon.distance_to(c.position)
	s.dragon_length = 2.4
	s.dragon_id = 7
	return s


## Thinks until past the first-sight alert.
func _think_twice(c: Creature, s: CreatureSenses) -> void:
	CreatureBrain.think(c, s, 0.25)
	c.timer = 0.0
	CreatureBrain.think(c, s, 0.25)


func test_content() -> void:
	var h := _archer_def()
	assert_eq(h.missile_def(), _arrow(), "the archer's missile is the arrow")
	assert_gt(h.missile_range, 50.0)
	assert_eq(HumanDef.by_id(&"footman").missile_def(), null, "footmen have none")
	var bad := HumanDef.new()
	bad.id = &"bad"
	bad.missile = &"arrow"
	bad.missile_range = 0.0
	assert_true(" ".join(bad.problems()).contains("missile_range"))


func test_reach() -> void:
	var ab := _arrow()
	var flat := ab.speed * ab.speed / ab.gravity
	assert_almost_eq(ArcherAim.reach(ab), flat * ArcherAim.RANGE_SHARE, 0.01, "90 % of the flat reach")
	assert_almost_eq(ArcherAim.reach(ab, _archer_def()), _archer_def().missile_range, 0.01, "capped by the archer")
	assert_true(ArcherAim.in_range(ab, _archer_def(), Vector3.ZERO, Vector3(0, 30, -100)))
	assert_false(ArcherAim.in_range(ab, _archer_def(), Vector3.ZERO, Vector3(0, 0, -160)))


func test_lead_hits_a_target_moving_steadily() -> void:
	var ab := _arrow()
	var from := Vector3(0, 10, 0)
	for case: Array in [[Vector3(0, 0, -80), Vector3(15, 0, 0)], [Vector3(60, 25, 40), Vector3(-10, 2, 18)], [Vector3(30, 5, 0), Vector3(0, 0, 0)]]:
		var start: Vector3 = case[0]
		var vel: Vector3 = case[1]
		var v := ArcherAim.aim(ab, null, from, start, vel)
		var aimed := ArcherAim.lead(ab, from, start, vel)
		var t := ArcherAim.flight_time(ab, from, aimed)
		var shot := _fly(ab, from, v, t)
		var there := start + vel * t
		assert_lt(shot.distance_to(there), 1.0, "a steady target at %s moving %s is met (%s vs %s)" % [start, vel, shot, there])
		var unled := _fly(ab, from, AbilityRules.lob_velocity(ab, from, start), t)
		if vel.length() > 1.0:
			assert_gt(unled.distance_to(there), 5.0, "without the lead it would miss")


func test_a_target_that_turns_is_missed() -> void:
	var ab := _arrow()
	var from := Vector3(0, 10, 0)
	var start := Vector3(0, 30, -90)
	var vel := Vector3(25, 0, 0)
	var v := ArcherAim.aim(ab, null, from, start, vel)
	var t := ArcherAim.flight_time(ab, from, ArcherAim.lead(ab, from, start, vel))
	var turned := start + vel.rotated(Vector3.UP, PI * 0.5) * t
	assert_gt(_fly(ab, from, v, t).distance_to(turned), 10.0, "a dragon that turned after the shot is long gone")


func test_spread_grows_with_distance() -> void:
	var ab := _arrow()
	var h := _archer_def()
	assert_gt(ArcherAim.spread(h, 120.0), ArcherAim.spread(h, 30.0))
	# Share of shots that come within 2 m of a still target.
	var share := func(dist: float) -> float:
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		var from := Vector3(0, 8, 0)
		var target := Vector3(0, 2, -dist)
		var t := ArcherAim.flight_time(ab, from, target)
		var hits := 0
		for i in 200:
			var p := _fly(ab, from, ArcherAim.aim(ab, h, from, target, Vector3.ZERO, rng), t)
			if p.distance_to(target) < 2.0:
				hits += 1
		return hits / 200.0
	var near: float = share.call(30.0)
	var far: float = share.call(130.0)
	gut.p("hits within 2 m: 30 m %.2f, 130 m %.2f" % [near, far])
	assert_gt(near, 0.8, "near shots mostly hit")
	assert_lt(far, 0.5, "far ones mostly miss")
	var a := RandomNumberGenerator.new()
	a.seed = 3
	var b := RandomNumberGenerator.new()
	b.seed = 3
	assert_eq(ArcherAim.aim(ab, h, Vector3.ZERO, Vector3(0, 0, -50), Vector3.ZERO, a),
			ArcherAim.aim(ab, h, Vector3.ZERO, Vector3(0, 0, -50), Vector3.ZERO, b), "the same seed, the same shot")


func test_a_fast_crossing_target_is_harder_to_hit() -> void:
	var h := _archer_def()
	var from := Vector3.ZERO
	var target := Vector3(0, 0, -80)
	assert_almost_eq(ArcherAim.crossing_speed(from, target, Vector3(0, 0, 24)), 0.0, 0.001, "flying straight at it: no crossing")
	assert_almost_eq(ArcherAim.crossing_speed(from, target, Vector3(24, 0, 0)), 24.0, 0.001, "across: all of it")
	assert_almost_eq(ArcherAim.crossing_speed(from, target, Vector3(3, 0, 4)), 3.0, 0.001)
	assert_gt(ArcherAim.spread(h, 80.0, 24.0), ArcherAim.spread(h, 80.0, 0.0) * 2.0, "a sprinting dragon crossing: over twice the error")
	assert_eq(ArcherAim.spread(h, 80.0), ArcherAim.spread(h, 80.0, 0.0), "still: as before")
	var cat := SiegeDef.by_id(&"catapult")
	assert_gt(ArcherAim.spread(cat, 80.0, 20.0), ArcherAim.spread(cat, 80.0))


func test_scatter_turns_the_shot() -> void:
	var v := Vector3(0, 0, -50)
	assert_almost_eq(ArcherAim.scatter(v, 0.1, 0.0).length(), 50.0, 0.01)
	assert_gt(ArcherAim.scatter(v, 0.0, 0.1).y, 0.0, "pitch error up")
	assert_ne(ArcherAim.scatter(v, 0.1, 0.0).x, 0.0, "yaw error to the side")


func test_archer_shoots_in_range_and_knifes_up_close() -> void:
	var c := Creature.new(1, _archer_def(), 1.0, Vector3.ZERO)
	var s := _senses(c, Vector3(0, 0, -60))
	_think_twice(c, s)
	assert_eq(c.state, Creature.State.SHOOT, "shoots at 60 m")
	assert_eq(c.want_speed, 0.0, "standing")
	assert_almost_eq(c.want_dir.z, -1.0, 0.01, "facing it")
	assert_gt(c.attack_cooldown, 0.0, "draws before the first arrow")
	var high := _senses(c, Vector3(20, 90, -20))
	high.dragon_above = 90.0
	CreatureBrain.think(c, high, 0.25)
	assert_eq(c.state, Creature.State.SHOOT, "a high flyer is shot at, not just watched")
	c.position = Vector3(0, 0, -57.5)
	CreatureBrain.think(c, _senses(c, Vector3(0, 0, -60)), 0.25)
	assert_eq(c.state, Creature.State.ATTACK, "the knife when it is right there")
	var far := Creature.new(2, _archer_def(), 1.0, Vector3.ZERO)
	far.home = Vector3(0, 0, -100)
	var seen_far := _senses(far, Vector3(0, 0, -150))
	seen_far.dragon_length = 3.6  # a big one is seen that far
	_think_twice(far, seen_far)
	assert_eq(far.state, Creature.State.CHASE, "out of range in the open: it closes in")


func test_archer_on_a_wall_waits() -> void:
	var site := CastleSite.new()
	site.def = CastleDef.by_id(&"fort")
	site.id = &"0_0"
	site.footprint = site.def.footprint
	site.layout_seed = 5
	site.centre = Vector3.ZERO
	site.base = 0.0
	var wall: CastleSegment = site.layout().of_kind(&"wall")[0]
	var p := site.transform() * wall.bounds.get_center()
	var top := CastleGround.stand(site, p.x, p.z, -INF)
	var c := Creature.new(1, _archer_def(), 1.0, Vector3(p.x, top, p.z))
	c.castle = site.id
	c.home = c.position
	assert_true(HumanBrain.on_wall(c, site))
	# A big dragon 105 m out and 105 m up: near its home, seen, out of range.
	var out := Vector3(c.position.x, 0, c.position.z).normalized()
	var s := _senses(c, c.position + out * 105.0 + Vector3.UP * 105.0)
	s.dragon_length = 3.6
	s.dragon_above = 105.0
	s.castle = site
	_think_twice(c, s)
	assert_eq(c.state, Creature.State.ALERT, "out of range from the wall: waits")
	assert_eq(c.want_speed, 0.0, "and stays on the wall")
	assert_gt(c.want_dir.dot(out), 0.9, "watching it")
	# An alarm heard on the wall: looks, stays.
	var calm := CreatureSenses.new()
	calm.castle = site
	c.alarm_id = 7
	c.alarm_time = 10.0
	c.alarm_pos = Vector3(0, 0, 0)
	c.state = Creature.State.PATROL
	CreatureBrain.think(c, calm, 0.25)
	assert_eq(c.state, Creature.State.ALERT, "an alarm: turns to look")
	assert_eq(c.want_speed, 0.0, "but keeps to its wall")


func test_sim_shoots_at_the_dragon() -> void:
	var sim := FaunaSim.new()
	var c := sim.spawn(_archer_def(), 1.0, Vector3.ZERO, sim.new_group())
	var dragon := Vector3(0, 0, -50)
	var dragons: Array[Dictionary] = [{"id": 7, "position": dragon, "length": 2.4, "centre": dragon + Vector3.UP,
			"velocity": Vector3(4, 0, 0)}]
	var shots: Array[Dictionary] = []
	for i in 100:  # 10 s
		for e in sim.step(0.1, [dragon] as Array[Vector3], dragons, []):
			if e["type"] == "shoot":
				shots.append(e)
	assert_eq(c.state, Creature.State.SHOOT)
	var ab := _arrow()
	assert_between(shots.size(), 3, 5, "about one arrow every %.1f s for 10 s (%d)" % [ab.cooldown, shots.size()])
	if shots.is_empty():
		return
	var e: Dictionary = shots[0]
	assert_eq(e["creature"], c)
	assert_eq(e["ability"], ab)
	assert_gt((e["origin"] as Vector3).y, 1.0, "from the bow hand")
	var v: Vector3 = e["velocity"]
	assert_almost_eq(v.length(), ab.speed, 0.5)
	assert_lt(v.z, 0.0, "toward the dragon")
	assert_gt(v.x, 0.0, "leading it to the side it moves")
	# Out of range (it walked off): no arrow.
	dragons[0]["centre"] = Vector3(0, 1, -400)
	dragons[0]["position"] = Vector3(0, 0, -400)
	c.attack_cooldown = 0.0
	c.state = Creature.State.SHOOT
	c.think_in = 10.0
	var none := sim.step(0.1, [dragon] as Array[Vector3], dragons, []).filter(func(x: Dictionary) -> bool: return x["type"] == "shoot")
	assert_eq(none.size(), 0, "nothing past its range")


func test_bow_pose() -> void:
	var drawn := BipedPose.at(0.0, 0.0, 1.4, BipedPose.BOW_RELEASE - 0.01, true, &"bow", false, true)
	assert_almost_eq(drawn.arm_r, BipedPose.BOW_ARM, 0.001, "the bow arm held out")
	assert_gt(drawn.arm_l, 1.4, "the string drawn to the face")
	assert_gt(drawn.twist, 0.2, "side-on")
	var loosed := BipedPose.at(0.0, 0.0, 1.4, BipedPose.BOW_RELEASE + BipedPose.BOW_SNAP, true, &"bow", false, true)
	assert_lt(loosed.arm_l, drawn.arm_l - 0.3, "it snaps forward as it lets go")
	var start := BipedPose.at(0.0, 0.0, 1.4, 0.0, true, &"bow", false, true)
	var end := BipedPose.at(0.0, 0.0, 1.4, 0.999, true, &"bow", false, true)
	assert_almost_eq(start.arm_l, end.arm_l, 0.02, "one shot flows into the next")
	var knife := BipedPose.at(0.0, 0.0, 1.4, 0.55, true, &"bow", false, false)
	assert_ne(knife.arm_r, BipedPose.BOW_ARM, "up close it swings as before")

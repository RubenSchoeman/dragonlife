extends GutTest
## Catapults: SiegeDef content, SiegeBrain (crew, range, wind-up, facing),
## crews in HumanBrain, throws in FaunaSim, breaking one, crews posted by
## the garrison, the mesh and the arm's cycle. See docs/design/siege.md,
## "Catapults".


func _cat() -> SiegeDef:
	return SiegeDef.by_id(&"catapult")


func _senses(c: Creature, dragon: Vector3, crew: int = 2) -> CreatureSenses:
	var s := CreatureSenses.new()
	s.dragon_pos = dragon
	s.dragon_centre = dragon + Vector3.UP
	s.dragon_dist = dragon.distance_to(c.position)
	s.dragon_length = 2.4
	s.dragon_id = 7
	s.crew_near = crew
	return s


## A sim with a catapult at the origin facing −Z and two crewmen behind it.
func _crewed(sim: FaunaSim) -> Array[Creature]:
	var cat := sim.spawn(_cat(), 1.0, Vector3.ZERO)
	var out: Array[Creature] = [cat]
	for side in 2:
		var spot := SiegeBrain.crew_spot(cat.position, cat.yaw, side)
		var man := sim.spawn(HumanDef.by_id(&"footman"), 1.0, spot, 3)
		man.home = spot
		man.post_of = cat.id
		out.append(man)
	return out


func test_content() -> void:
	var d := _cat()
	assert_not_null(d)
	assert_eq(FaunaDef.find(&"catapult"), d, "FaunaDef.find looks in siege")
	assert_true(d.is_siege())
	assert_eq(d.missile_def(), AbilityDef.load_by_id(&"catapult_stone"))
	assert_eq(d.missile_def().shooter, &"siege")
	assert_eq(d.problems(), PackedStringArray())
	assert_almost_eq(d.damage_taken(100.0), 50.0, 0.001, "bites and claws: half")
	assert_almost_eq(d.damage_taken(100.0, true), 100.0, 0.001, "fire and stones: full")
	assert_almost_eq(LevelRules.creature_kill_xp(d, false), d.kill_xp, 0.001, "XP from its own number, not its mass")
	var bad := SiegeDef.new()
	bad.id = &"bad"
	bad.max_range = 10.0
	bad.min_range = 20.0
	assert_true(" ".join(bad.problems()).contains("max_range"))


func test_range() -> void:
	var d := _cat()
	var ab := d.missile_def()
	assert_almost_eq(ArcherAim.reach(ab, d), minf(ab.speed * ab.speed / ab.gravity * 0.9, d.max_range), 0.01)
	assert_false(ArcherAim.in_range(ab, d, Vector3.ZERO, Vector3(0, 0, -20)), "too near to throw at")
	assert_true(ArcherAim.in_range(ab, d, Vector3.ZERO, Vector3(0, 0, -80)))
	assert_false(ArcherAim.in_range(ab, d, Vector3.ZERO, Vector3(0, 0, -200)), "too far")


func test_brain() -> void:
	var c := Creature.new(1, _cat(), 1.0, Vector3.ZERO)
	CreatureBrain.think(c, _senses(c, Vector3(0, 0, -80), 0), 0.25)
	assert_eq(c.state, Creature.State.IDLE, "no crew: it stands")
	CreatureBrain.think(c, _senses(c, Vector3(60, 0, 50)), 0.25)
	assert_eq(c.state, Creature.State.SHOOT, "crewed and in range: winds up")
	assert_eq(c.target, -7)
	assert_eq(c.want_speed, 0.0, "it never moves")
	assert_gt(c.want_dir.x, 0.5, "turns toward it")
	var ab := _cat().missile_def()
	assert_almost_eq(c.attack_cooldown, ab.cooldown * (1.0 - SiegeBrain.START), 0.01, "the wind-up from rest")
	CreatureBrain.think(c, _senses(c, Vector3(0, 0, -15)), 0.25)
	assert_eq(c.state, Creature.State.IDLE, "too near: it can do nothing")
	assert_false(SiegeBrain.facing(c, Vector3(60, 0, 50)), "facing −Z, not the dragon")
	assert_true(SiegeBrain.facing(c, Vector3(0, 0, -50)))


func test_throws_with_crew_and_stops_without() -> void:
	var sim := FaunaSim.new()
	var all := _crewed(sim)
	var cat := all[0]
	var dragon := Vector3(10, 0, -80)
	var dragons: Array[Dictionary] = [{"id": 7, "position": dragon, "length": 2.4, "centre": dragon + Vector3.UP}]
	var throws: Array[Dictionary] = []
	for i in 300:  # 30 s
		for e in sim.step(0.1, [dragon] as Array[Vector3], dragons, []):
			if e["type"] == "shoot":
				throws.append(e)
	var ab := _cat().missile_def()
	assert_between(throws.size(), 2, 4, "about one stone every %.0f s (%d in 30 s)" % [ab.cooldown, throws.size()])
	for e in throws:
		assert_eq(e["creature"], cat)
		assert_eq(e["ability"], ab)
		assert_almost_eq((e["origin"] as Vector3).y, _cat().release_height, 0.01, "from the arm")
	for man in all.slice(1):
		assert_lt(man.position.distance_to(cat.position), _cat().crew_reach, "%s keeps to his post" % man.describe())
	# Kill the crew: no more stones.
	for man in all.slice(1):
		sim.damage(man.id, 1000.0)
	sim.take_events()
	var after := 0
	for i in 200:
		for e in sim.step(0.1, [dragon] as Array[Vector3], dragons, []):
			if e["type"] == "shoot":
				after += 1
	assert_eq(after, 0, "without crew it stands idle")
	assert_eq(cat.state, Creature.State.IDLE)


func test_crew_stays_then_defends_then_is_free() -> void:
	var sim := FaunaSim.new()
	var all := _crewed(sim)
	var man := all[1]
	var s := CreatureSenses.new()
	s.dragon_pos = Vector3(0, 0, -60)
	s.dragon_dist = 60.0
	s.dragon_length = 2.4
	s.dragon_id = 7
	s.post_pos = all[0].position
	s.post_yaw = all[0].yaw
	CreatureBrain.think(man, s, 0.25)
	assert_ne(man.state, Creature.State.CHASE, "a dragon 60 m off: he stays at the catapult")
	assert_eq(man.want_speed, 0.0)
	s.dragon_pos = Vector3(0, 0, -8)
	s.dragon_dist = 8.0
	CreatureBrain.think(man, s, 0.25)
	man.timer = 0.0
	CreatureBrain.think(man, s, 0.25)
	assert_true(man.state in [Creature.State.CHASE, Creature.State.ATTACK], "one right by it: he fights (%s)" % man.state_name())
	s.post_pos = Vector3.INF
	CreatureBrain.think(man, s, 0.25)
	assert_eq(man.post_of, 0, "the catapult is gone: he is crew no more")


func test_breaking_one() -> void:
	var sim := FaunaSim.new()
	var cat := sim.spawn(_cat(), 1.0, Vector3.ZERO)
	assert_false(sim.damage(cat.id, 300.0), "300 from bites: 150 taken")
	assert_almost_eq(cat.health, 250.0, 0.01)
	assert_true(sim.damage(cat.id, 250.0, -1, true), "fire finishes it")
	var died := sim.take_events().filter(func(e: Dictionary) -> bool: return e["type"] == "died")
	assert_eq(died.size(), 1)


func test_garrison_posts_crews() -> void:
	var site := CastleSite.new()
	site.def = CastleDef.by_id(&"castle")
	site.id = &"k"
	site.footprint = site.def.footprint
	site.layout_seed = 9
	site.centre = Vector3.ZERO
	site.base = 0.0
	var sim := FaunaSim.new()
	var service := GarrisonService.new(sim)
	service.extra.append(site)
	sim.castles = func(id: StringName) -> CastleSite: return service.find(id)
	service.update([Vector3.ZERO])
	var cats: Array[Creature] = []
	for c: Creature in sim.creatures.values():
		if c.def is SiegeDef:
			cats.append(c)
	assert_eq(cats.size(), site.def.catapults)
	for cat in cats:
		var spot := site.layout().catapult_spots
		var crew := 0
		for c: Creature in sim.creatures.values():
			if c.post_of == cat.id:
				crew += 1
				assert_eq((c.def as HumanDef).role, &"footman", "crews are footmen")
				assert_lt(c.position.distance_to(cat.position), _cat().crew_reach, "standing by it")
		assert_eq(crew, _cat().crew, "%s has its crew" % cat.describe())
		var out := Vector3(cat.position.x - site.centre.x, 0, cat.position.z - site.centre.z).normalized()
		assert_gt(cat.forward().dot(out), 0.9, "faces out of the castle")
		assert_false(spot.is_empty())


func test_mesh_and_arm() -> void:
	var m := CreatureMeshBuilder.build(_cat())
	for key in ["body", "arm"]:
		assert_true(m[key] is ArrayMesh, key)
	assert_true(m.has("axle"))
	var body: AABB = (m["body"] as ArrayMesh).get_aabb()
	assert_between(body.size.z, 4.0, 5.0, "about 4.6 m long")
	assert_almost_eq(SiegeBrain.arm_angle(0.0), SiegeBrain.ARM_COCKED, 0.001, "cocked as the stone leaves")
	assert_almost_eq(SiegeBrain.arm_angle(SiegeBrain.THROW), SiegeBrain.ARM_STOP, 0.001, "against the stop beam")
	assert_almost_eq(SiegeBrain.arm_angle(SiegeBrain.LOWERED), SiegeBrain.ARM_REST, 0.001)
	assert_almost_eq(SiegeBrain.arm_angle(0.999), SiegeBrain.ARM_COCKED, 0.01, "one throw flows into the next")
	# The arm's end over the axle at the stop: about where the stone leaves.
	var tip := Vector3(0, 0, CreatureMeshBuilder.CATAPULT_ARM).rotated(Vector3.RIGHT, SiegeBrain.ARM_STOP) + (m["axle"] as Vector3)
	assert_almost_eq(tip.y, _cat().release_height, 0.5)

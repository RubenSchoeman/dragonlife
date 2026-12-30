extends GutTest
## Fauna rules: CreatureBrain per behaviour, CreatureMotion on made-up
## ground, FaunaSim (predators, events) and CreatureState packing.


## Flat ground at y = 0, with a lake (water 5 m deep, floor at -5) where x > 50.
class LakeTerrain:
	extends CreatureTerrain
	func sample(x: float, _z: float) -> Vector2:
		return Vector2(-5.0, 5.0) if x > 50.0 else Vector2(0.0, 0.0)


func _def(id: StringName) -> FaunaDef:
	return ContentRegistry.get_def("fauna", id) as FaunaDef


func _senses_with_dragon(at: Vector3, length: float = 2.4) -> CreatureSenses:
	var s := CreatureSenses.new()
	s.dragon_pos = at
	s.dragon_dist = at.length()
	s.dragon_length = length
	s.dragon_id = 7
	return s


func test_shipped_fauna_covers_every_behaviour() -> void:
	var seen := {}
	for def: FaunaDef in ContentRegistry.all("fauna") + ContentRegistry.all("humans") + ContentRegistry.all("siege"):
		seen[def.behaviour] = true
		if def is SiegeDef:
			continue  # never moves or flees (test_siege)
		assert_gt(def.run_speed, def.walk_speed, "%s runs faster than it walks" % def.id)
		assert_gt(def.calm_distance, def.flee_distance, "%s calms further out than it gets scared" % def.id)
		var penned := false
		for farm: FarmDef in ContentRegistry.all("farms"):
			penned = penned or farm.pens.has(def.id)
		assert_true(def is HumanDef or penned or not def.habitats.is_empty(), "%s lives somewhere (humans: in castles; farm animals: in pens)" % def.id)
		assert_true(not (def is HumanDef) or def.habitats.is_empty(), "%s: humans have no habitats" % def.id)
	for b in FaunaDef.BEHAVIOURS:
		assert_true(seen.has(b), "some creature is a %s" % b)


func test_grazer_flees_a_near_dragon_and_calms_down() -> void:
	var c := Creature.new(1, _def(&"deer"))
	CreatureBrain.think(c, _senses_with_dragon(Vector3(10, 0, 0)), 0.25)
	assert_eq(c.state, Creature.State.FLEE)
	assert_almost_eq(c.want_dir.x, -1.0, 0.01, "runs away from the dragon")
	assert_eq(c.want_speed, c.def.run_speed)
	# Between flee and calm distance it keeps running.
	CreatureBrain.think(c, _senses_with_dragon(Vector3(60, 0, 0)), 0.25)
	assert_eq(c.state, Creature.State.FLEE)
	CreatureBrain.think(c, _senses_with_dragon(Vector3(200, 0, 0)), 0.25)
	assert_ne(c.state, Creature.State.FLEE, "far enough: calm again")


func test_grazer_ignores_a_far_dragon_and_grazes_or_wanders() -> void:
	var c := Creature.new(2, _def(&"deer"))
	CreatureBrain.think(c, _senses_with_dragon(Vector3(100, 0, 0)), 0.25)
	assert_true(c.state == Creature.State.GRAZE or c.state == Creature.State.WANDER, c.state_name())


func test_flight_tires_then_walks() -> void:
	var c := Creature.new(3, _def(&"deer"))
	var s := _senses_with_dragon(Vector3(10, 0, 0))
	for i in int(c.def.flee_seconds / 0.25) + 2:
		CreatureBrain.think(c, s, 0.25)
	assert_gt(c.tired, 0.0, "tired after flee_seconds")
	assert_lt(c.want_speed, c.def.run_speed, "a tired animal cannot run")


func test_prey_zigzags() -> void:
	var c := Creature.new(4, _def(&"rabbit"))
	var dirs := {}
	for i in 12:
		CreatureBrain.think(c, _senses_with_dragon(Vector3(10, 0, 0)), 0.25)
		dirs[snappedf(c.want_dir.z, 0.01)] = true
	assert_gt(dirs.size(), 2, "the flight heading changes")


func test_grazer_flees_a_predator_that_hunts_it() -> void:
	var c := Creature.new(5, _def(&"deer"))
	var s := CreatureSenses.new()
	s.predator_pos = Vector3(0, 0, 10)
	s.predator_dist = 10.0
	CreatureBrain.think(c, s, 0.25)
	assert_eq(c.state, Creature.State.FLEE)
	assert_almost_eq(c.want_dir.z, -1.0, 0.01)


func test_predator_chases_and_attacks_prey_but_flees_big_dragons() -> void:
	var wolf := Creature.new(6, _def(&"wolf"))
	var rabbit := Creature.new(7, _def(&"rabbit"), 1.0, Vector3(20, 0, 0))
	var s := CreatureSenses.new()
	s.prey = rabbit
	s.prey_dist = 20.0
	CreatureBrain.think(wolf, s, 0.25)
	assert_eq(wolf.state, Creature.State.CHASE)
	assert_eq(wolf.target, 7)
	rabbit.position = Vector3(1, 0, 0)
	s.prey_dist = 1.0
	CreatureBrain.think(wolf, s, 0.25)
	assert_eq(wolf.state, Creature.State.ATTACK)
	CreatureBrain.think(wolf, _senses_with_dragon(Vector3(10, 0, 0), 2.4), 0.25)
	assert_eq(wolf.state, Creature.State.FLEE, "an adult dragon is a threat")
	var hunter := Creature.new(8, _def(&"wolf"))
	CreatureBrain.think(hunter, _senses_with_dragon(Vector3(10, 0, 0), 0.8), 0.25)
	assert_eq(hunter.state, Creature.State.CHASE, "a hatchling is prey")
	assert_eq(hunter.target, -7, "dragons are targets with negative ids")


func test_motion_turns_moves_and_stays_on_land() -> void:
	var c := Creature.new(9, _def(&"deer"), 1.0, Vector3(40, 0, 0))
	c.want_dir = Vector3(1, 0, 0)
	c.want_speed = c.def.run_speed
	var terrain := LakeTerrain.new()
	for i in 200:
		CreatureMotion.step(c, terrain, 0.05)
	assert_lt(c.position.x, 50.0, "never walks into deep water")
	assert_true(c.blocked, "it knows it is blocked")
	assert_almost_eq(c.yaw, -PI * 0.5, 0.05, "turned to face +X")


func test_fish_stay_in_the_lake_at_depth() -> void:
	var c := Creature.new(10, _def(&"fish"), 1.0, Vector3(60, -2, 0))
	c.want_dir = Vector3(-1, 0, 0)
	c.want_speed = 3.0
	c.want_y = 1.0
	c.state = Creature.State.SWIM
	var terrain := LakeTerrain.new()
	for i in 200:
		CreatureMotion.step(c, terrain, 0.05)
	assert_gt(c.position.x, 50.0, "a fish does not swim onto land")
	assert_lte(c.position.y, TerrainShape.SEA_LEVEL - c.def.swim_depth_min + 0.001, "stays under water")
	assert_gte(c.position.y, -5.0 + CreatureMotion.FISH_FLOOR_GAP - 0.001, "stays above the floor")


func test_sim_wolf_kills_rabbit_and_reports_it() -> void:
	var sim := FaunaSim.new(CreatureTerrain.new())
	var wolf := sim.spawn(_def(&"wolf"), 1.0, Vector3(0, 0, 0))
	var rabbit := sim.spawn(_def(&"rabbit"), 1.0, Vector3(1.0, 0, 0))
	rabbit.tired = 1000.0  # cannot run away
	var died := []
	var viewers: Array[Vector3] = [Vector3.ZERO]
	var none: Array[Dictionary] = []
	for i in 400:
		for e in sim.step(0.05, viewers, none, none):
			if e["type"] == "died":
				died.append(e)
		if not died.is_empty():
			break
	assert_eq(died.size(), 1, "the wolf killed the rabbit")
	if died.size() == 1:
		assert_eq((died[0]["creature"] as Creature).id, rabbit.id)
		assert_eq(died[0]["killer"], wolf.id)
	assert_null(sim.get_creature(rabbit.id), "dead animals leave the sim")


func test_sim_predator_bites_small_dragon() -> void:
	var sim := FaunaSim.new(CreatureTerrain.new())
	sim.spawn(_def(&"wolf"), 1.0, Vector3(0, 0, 0))
	var dragons: Array[Dictionary] = [{"id": 3, "position": Vector3(1.0, 0, 0), "length": 0.8}]
	var viewers: Array[Vector3] = [Vector3.ZERO]
	var none: Array[Dictionary] = []
	var bites := 0
	for i in 100:
		for e in sim.step(0.05, viewers, dragons, none):
			if e["type"] == "bite_dragon" and e["dragon"] == 3:
				bites += 1
	assert_gt(bites, 2, "a wolf bites a hatchling-sized dragon")


func test_sim_far_animals_step_less_often() -> void:
	var sim := FaunaSim.new(CreatureTerrain.new())
	var near := sim.spawn(_def(&"deer"), 1.0, Vector3(0, 0, 0))
	var far := sim.spawn(_def(&"deer"), 1.0, Vector3(1000, 0, 0))
	for c: Creature in [near, far]:
		c.state = Creature.State.WANDER
		c.timer = 100.0
		c.want_dir = Vector3(0, 0, -1)
		c.want_speed = 1.0
		c.speed = 1.0
	var viewers: Array[Vector3] = [Vector3.ZERO]
	var none: Array[Dictionary] = []
	var step := FaunaSim.NEAR_STEP
	sim.step(step, viewers, none, none)
	assert_almost_eq(near.position.z, -step, 0.01, "a near animal steps every sim step")
	assert_eq(far.position.z, 0.0, "a far animal waits")
	var waited := step
	while waited + 0.0001 < FaunaSim.FAR_STEP:
		sim.step(step, viewers, none, none)
		waited += step
	assert_almost_eq(far.position.z, -FaunaSim.FAR_STEP, 0.02, "then catches up in one step")


func test_damage_kills_and_reports() -> void:
	var sim := FaunaSim.new()
	var deer := sim.spawn(_def(&"deer"), 1.0, Vector3.ZERO)
	assert_false(sim.damage(deer.id, 10.0), "a scratch")
	assert_true(sim.damage(deer.id, 1000.0, -2), "a kill")
	var events := sim.take_events()
	assert_eq(events.size(), 1)
	assert_eq(events[0]["killer"], -2)
	assert_eq(sim.census(), {})


func test_creature_state_round_trip() -> void:
	var c := Creature.new(42, _def(&"deer"), 1.1, Vector3(1.5, -2.25, 300.0))
	c.yaw = 2.0
	c.speed = 7.5
	c.state = Creature.State.FLEE
	c.health = c.def.health_for(1.1) * 0.5
	c.held_by = 9
	c.effects.apply(AbilityDef.load_by_id(&"fire_breath"), Vector3.ZERO, Vector3.FORWARD)
	var bytes := CreatureState.pack_all([CreatureState.capture(c)])
	assert_eq(bytes.size(), CreatureState.SIZE)
	var s := CreatureState.unpack_all(bytes)[0]
	assert_eq(s.id, 42)
	assert_eq(s.position, Vector3(1.5, -2.25, 300.0))
	assert_almost_eq(s.yaw, 2.0, 0.01)
	assert_almost_eq(s.speed, 7.5, 0.01)
	assert_eq(s.state, Creature.State.FLEE)
	assert_almost_eq(s.health, 0.5, 0.01)
	assert_eq(s.held_by, 9)
	assert_eq(s.effects, StatusEffects.BURNING)


func test_meshes_build_for_every_animal() -> void:
	for def: FaunaDef in ContentRegistry.all("fauna"):
		var m := CreatureMeshBuilder.build(def)
		assert_not_null(m.get("body"), "%s has a body" % def.id)
		assert_gt((m["body"] as ArrayMesh).get_surface_count(), 0)


func test_sim_predator_bites_an_egg_and_grazers_ignore_it() -> void:
	var viewers: Array[Vector3] = [Vector3(10, 0, 0)]
	var dragons: Array[Dictionary] = [{"id": 3, "position": Vector3(10, 0, 0), "length": 0.72, "egg": true}]
	var none: Array[Dictionary] = []
	var sim := FaunaSim.new(CreatureTerrain.new())
	sim.spawn(_def(&"wolf"), 1.0, Vector3(0, 0, 0))
	var bites := 0
	for i in 200:
		for e in sim.step(0.05, viewers, dragons, none):
			if e["type"] == "bite_dragon" and e["dragon"] == 3:
				bites += 1
	assert_gt(bites, 2, "a wolf bites an egg as it bites a hatchling (%d)" % bites)
	var calm := FaunaSim.new(CreatureTerrain.new())
	var deer := calm.spawn(_def(&"deer"), 1.0, Vector3(13, 0, 2))
	var fled := false
	for i in 100:
		calm.step(0.05, viewers, dragons, none)
		fled = fled or deer.state == Creature.State.FLEE
	assert_false(fled, "a deer takes no notice of an egg")
	dragons[0]["egg"] = false
	for i in 20:
		calm.step(0.05, viewers, dragons, none)
		fled = fled or deer.state == Creature.State.FLEE
	assert_true(fled, "but it runs from a hatched dragon")


func test_herd_alarm_sends_a_member_running_that_saw_nothing() -> void:
	var c := Creature.new(20, _def(&"horse"))
	var s := _senses_with_dragon(Vector3(300, 0, 0))
	s.group_centre = Vector3(5, 0, 0)
	s.herd_alarm = Vector3(0, 0, 40)
	CreatureBrain.think(c, s, 0.25)
	assert_eq(c.state, Creature.State.FLEE, "a herd member runs from what another saw")
	assert_almost_eq(c.want_dir.z, -1.0, 0.01, "away from that point")
	assert_eq(c.spooked_by, Vector3.INF, "it did not see the danger itself")
	s.herd_alarm = Vector3.INF
	CreatureBrain.think(c, s, 0.25)
	assert_ne(c.state, Creature.State.FLEE, "no one sees it any more: calm")
	# A deer is not a herd animal: the same alarm leaves it calm.
	var deer := Creature.new(21, _def(&"deer"))
	var s2 := _senses_with_dragon(Vector3(300, 0, 0))
	s2.herd_alarm = Vector3(0, 0, 40)
	CreatureBrain.think(deer, s2, 0.25)
	assert_ne(deer.state, Creature.State.FLEE)


func test_sim_a_whole_herd_runs_from_a_dragon_one_saw() -> void:
	var sim := FaunaSim.new(CreatureTerrain.new())
	var horse := _def(&"horse")
	var near := sim.spawn(horse, 1.0, Vector3(0, 0, 0), 9)
	var far := sim.spawn(horse, 1.0, Vector3(-80, 0, 0), 9)
	var dragons: Array[Dictionary] = [{"id": 3, "position": Vector3(40, 0, 0), "length": 6.0}]
	var viewers: Array[Vector3] = [Vector3.ZERO]
	var none: Array[Dictionary] = []
	for i in 20:
		sim.step(0.05, viewers, dragons, none)
	assert_eq(near.state, Creature.State.FLEE, "the horse that sees the dragon runs")
	assert_eq(far.state, Creature.State.FLEE, "the one 120 m off runs with it")
	assert_lt(far.want_dir.x, -0.9, "away from the dragon")
	var gone: Array[Dictionary] = []
	for i in 20:
		sim.step(0.05, viewers, gone, none)
	assert_ne(far.state, Creature.State.FLEE, "the dragon gone, the herd calms")


func test_sim_a_dragon_hidden_in_steam_is_not_seen() -> void:
	# Phase 31 task b3: a dragon in a steam cloud is seen only from close by.
	var sim := FaunaSim.new(CreatureTerrain.new())
	var horse := _def(&"horse")
	var h := sim.spawn(horse, 1.0, Vector3(0, 0, 0), 9)
	var dragons: Array[Dictionary] = [{"id": 3, "position": Vector3(20, 0, 0), "length": 6.0, "seen": PatchField.HIDE_SEEN}]
	var viewers: Array[Vector3] = [Vector3.ZERO]
	var none: Array[Dictionary] = []
	for i in 20:
		sim.step(0.05, viewers, dragons, none)
	assert_ne(h.state, Creature.State.FLEE, "the horse does not see the dragon in the steam")
	dragons[0].erase("seen")
	for i in 20:
		sim.step(0.05, viewers, dragons, none)
	assert_eq(h.state, Creature.State.FLEE, "out of the steam it does")


func test_farm_animals_have_bodies_and_meats() -> void:
	for id: StringName in [&"cow", &"pig", &"sheep", &"chicken"]:
		var def := _def(id)
		assert_not_null(def, "%s is content" % id)
		assert_true(def.habitats.is_empty(), "%s is never wild-spawned" % id)
		assert_ne(def.meat_food, &"meat", "%s has its own meat" % id)
		assert_not_null(FoodDef.load_by_id(def.meat_food))
	var hen := CreatureMeshBuilder.build(_def(&"chicken"))
	assert_eq((hen["hips"] as Array).size(), 2, "a bird stands on two legs")
	assert_eq((hen["wings"] as Array).size(), 2, "and has two wings")
	assert_eq((CreatureMeshBuilder.build(_def(&"cow"))["hips"] as Array).size(), 4)
	# Game-scale masses: an adult (120 kg) carries any cow, not a horse.
	var adult := DragonDef.new()
	assert_true(CombatRules.can_carry(adult, _def(&"cow").mass_for(_def(&"cow").scale_max)), "even the biggest cow")
	assert_false(CombatRules.can_carry(adult, _def(&"horse").mass_for(1.0)))
	var view := CreatureView.new(_def(&"chicken"), 1.0)
	add_child_autofree(view)
	assert_eq(view._wings.size(), 2, "the view hinges both wings")


func test_a_human_let_go_of_stands_upright_again() -> void:
	# Held, the view takes the jaw's tilted frame; once let go only its
	# facing and size remain (it once kept the tilt and ran about on its side).
	var def := ContentRegistry.get_def("humans", &"knight") as FaunaDef
	var view := CreatureView.new(def, 1.2)
	add_child_autofree(view)
	var s := CreatureState.new()
	s.yaw = 0.7
	s.state = Creature.State.WANDER
	view.push(s, 0.0)
	view.push(s, 0.1)
	view.basis = Basis(Vector3(1.0, 0.0, 0.0), 1.2) * Basis(Vector3.FORWARD, 1.4) * Basis.from_scale(Vector3.ONE * 1.2)
	view._do_process(0.016)
	var up := view.global_transform.basis.y.normalized()
	assert_almost_eq(up.dot(Vector3.UP), 1.0, 0.001, "stands upright")
	assert_almost_eq(view.global_transform.basis.get_scale().x, 1.2, 0.001, "keeps its size")
	assert_almost_eq(view.rotation.y, 0.7, 0.001, "faces its way")


func test_horse_body_has_a_raised_head_and_outruns_the_others() -> void:
	var horse := _def(&"horse")
	assert_true(horse.herd)
	assert_eq(horse.feature, &"mane")
	for def: FaunaDef in ContentRegistry.all("fauna"):
		if def.id != &"horse" and def.behaviour != FaunaDef.FISH:
			assert_gt(horse.run_speed, def.run_speed, "a horse outruns a %s" % def.id)
	var m := CreatureMeshBuilder.build(horse)
	var top := (m["body"] as ArrayMesh).get_aabb().end.y
	assert_gt(top, horse.height + horse.neck_rise, "the head is carried above the back")
	assert_eq(horse.habitats.keys(), [&"plains"])


func test_big_cats_are_dragon_allies_with_their_look() -> void:
	for id in [&"leopard", &"snow_leopard", &"black_panther"]:
		var def := _def(id)
		assert_not_null(def, "%s is in content" % id)
		if def == null:
			continue
		assert_eq(def.behaviour, FaunaDef.PREDATOR, "%s hunts" % id)
		assert_true(def.dragon_ally, "%s is a friend of dragons" % id)
		assert_eq(def.feature, &"cat", "%s looks like a cat" % id)
		assert_false(def.habitats.is_empty(), "%s lives somewhere" % id)
	assert_true(_def(&"snow_leopard").habitats.has(&"snow"), "the snow leopard lives in the snow")
	assert_true(_def(&"black_panther").habitats.has(&"swamp"), "the black panther lives in the swamp")
	assert_false(_def(&"wolf").dragon_ally, "a wolf is no friend of dragons")


func test_ally_never_hunts_or_flees_a_dragon() -> void:
	var cat := Creature.new(6, _def(&"leopard"))
	CreatureBrain.think(cat, _senses_with_dragon(Vector3(5, 0, 0), 0.8), 0.25)
	assert_ne(cat.state, Creature.State.CHASE, "a hatchling is no prey to a leopard")
	assert_ne(cat.state, Creature.State.FLEE, "nor does it run")
	var cat2 := Creature.new(7, _def(&"leopard"))
	CreatureBrain.think(cat2, _senses_with_dragon(Vector3(5, 0, 0), 2.4), 0.25)
	assert_ne(cat2.state, Creature.State.FLEE, "it does not run from an adult dragon")


func test_ally_goes_for_a_dragons_foe() -> void:
	var cat := Creature.new(6, _def(&"leopard"))
	var s := _senses_with_dragon(Vector3(5, 0, 0), 2.4)
	s.foe_pos = Vector3(20, 0, 0)
	s.foe_dist = 20.0
	s.foe_target = 42
	CreatureBrain.think(cat, s, 0.25)
	assert_eq(cat.state, Creature.State.CHASE)
	assert_eq(cat.target, 42, "it chases the foe")
	s.foe_pos = Vector3(1, 0, 0)
	s.foe_dist = 1.0
	CreatureBrain.think(cat, s, 0.25)
	assert_eq(cat.state, Creature.State.ATTACK, "and attacks it close up")


func test_sim_leopard_defends_a_bitten_dragon() -> void:
	var sim := FaunaSim.new(CreatureTerrain.new())
	var cat := sim.spawn(_def(&"leopard"), 1.0, Vector3(0, 0, 0))
	var wolf := sim.spawn(_def(&"wolf"), 1.0, Vector3(15, 0, 0))
	wolf.tired = 1000.0
	var dragons: Array[Dictionary] = [{"id": 3, "position": Vector3(16, 0, 0), "length": 0.8}]
	var viewers: Array[Vector3] = [Vector3.ZERO]
	var none: Array[Dictionary] = []
	var cat_bites_dragon := 0
	var wolf_bites := 0
	var wolf_dead := false
	for i in 600:
		for e in sim.step(0.05, viewers, dragons, none):
			if e["type"] == "bite_dragon":
				if e["creature"] == cat:
					cat_bites_dragon += 1
				else:
					wolf_bites += 1
					sim.dragon_attacked((e["creature"] as Creature).id)  # as FaunaService does
			elif e["type"] == "died" and e["creature"] == wolf:
				wolf_dead = true
				assert_eq(e["killer"], cat.id, "the leopard killed it")
		if wolf_dead:
			break
	assert_gt(wolf_bites, 0, "the wolf bit the hatchling")
	assert_true(wolf_dead, "the leopard went for the wolf and killed it")
	assert_eq(cat_bites_dragon, 0, "the leopard never bit the dragon")


func test_sim_leopard_goes_for_a_human_player_who_hurt_a_dragon() -> void:
	var sim := FaunaSim.new(CreatureTerrain.new())
	var cat := sim.spawn(_def(&"leopard"), 1.0, Vector3(0, 0, 0))
	var dragons: Array[Dictionary] = [
		{"id": 3, "position": Vector3(30, 0, 0), "length": 2.4},
		{"id": 9, "position": Vector3(25, 0, 0), "length": 0.5, "human": true}]
	var viewers: Array[Vector3] = [Vector3.ZERO]
	var none: Array[Dictionary] = []
	var bitten := false
	for i in 200:
		for e in sim.step(0.05, viewers, dragons, none):
			assert_ne(e.get("dragon", 0), 3, "never bites the dragon")
			if e["type"] == "bite_dragon" and e["dragon"] == 9:
				bitten = true
		if i == 10:
			assert_eq(cat.target, 0, "no foe yet: it leaves the human alone")
			sim.dragon_attacked(-9)
		if bitten:
			break
	assert_true(bitten, "it bit the human player who hurt a dragon")
	sim.time += FaunaSim.FOE_SECONDS + 1.0
	sim.step(0.05, viewers, dragons, none)
	assert_true(sim.dragon_foes.is_empty(), "a foe is forgotten after a while")

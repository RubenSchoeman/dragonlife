extends GutTest
## Raid march and attack (Phase 21 task 3): RaidRules.party_roles and
## turn_home, the raiders' targets in FaunaSim (eggs and young, then the
## mate, then the players; only within RaidRules.AREA of the nest),
## HumanBrain's march, and GarrisonService sending a party out of the gate,
## keeping it when the castle folds, and taking it back.
## See docs/design/raids.md, "March and attack".


class CastleTerrain:
	extends CreatureTerrain
	var ground := CastleGround.new()

	func sample(x: float, z: float) -> Vector2:
		return Vector2(ground.height_at(x, z, 17.0), 0.0)


var _sim: FaunaSim
var _service: GarrisonService
var _site: CastleSite


func before_each() -> void:
	_sim = FaunaSim.new(CastleTerrain.new())
	_sim.castles = func(id: StringName) -> CastleSite: return _service.find(id)
	_service = GarrisonService.new(_sim)
	_site = CastleSite.new()
	_site.def = CastleDef.by_id(&"castle")
	_site.id = &"a"
	_site.footprint = _site.def.footprint
	_site.layout_seed = 11
	_site.centre = Vector3(0.0, 20.0, 0.0)
	_site.base = 20.0
	_site.ground_high = 19.7
	_site.ground_low = 17.0
	_site.yaw = 0.4
	_service.extra.append(_site)
	(_sim.terrain as CastleTerrain).ground.extra.append(_site)


func _raiders() -> Array[Creature]:
	var out: Array[Creature] = []
	for c: Creature in _sim.creatures.values():
		if c.raid != 0 and c.def is HumanDef:
			out.append(c)
	return out


func test_party_roles_in_order_without_catapults_and_horses() -> void:
	var g := CastleGarrison.of(_site)
	var avail := {}
	for role in g.roles():
		avail[role] = g.count(role)
	var roles := RaidRules.party_roles(g.roles(), avail, 13)
	assert_eq(roles.size(), 13)
	assert_eq(roles.count(&"footman"), 10, "footmen first")
	assert_eq(roles.count(&"archer"), 3, "then archers")
	assert_false(roles.has(&"catapult") or roles.has(&"horse"))
	roles = RaidRules.party_roles(g.roles(), avail, 100)
	assert_eq(roles[-1], &"knight", "knights go last")
	assert_eq(roles.size(), g.humans_left(), "at most everyone")
	avail[&"footman"] = 1
	roles = RaidRules.party_roles(g.roles(), avail, 3)
	assert_eq(roles, [&"footman", &"archer", &"archer"] as Array[StringName], "only those free to go")


func test_turn_home() -> void:
	var def := _site.def
	var day := 1200.0
	var stay := RaidRules.raid_seconds(def, day)
	assert_almost_eq(stay, 300.0, 0.01, "6 in-game hours")
	assert_eq(RaidRules.turn_home(6, 0, 0, INF, 10.0, false, def, day), "", "marching: not yet")
	assert_eq(RaidRules.turn_home(6, 2, 0, 5.0, 10.0, true, def, day), "", "a third dead: on")
	assert_ne(RaidRules.turn_home(6, 3, 0, 5.0, 10.0, true, def, day), "", "half dead: home")
	assert_ne(RaidRules.turn_home(2, 0, 2, 5.0, 10.0, true, def, day), "", "each struck down an egg or young")
	assert_ne(RaidRules.turn_home(6, 0, 0, 5.0, 10.0, false, def, day), "", "at the nest, nothing left")
	assert_eq(RaidRules.turn_home(6, 0, 0, stay - 1.0, stay, true, def, day), "")
	assert_ne(RaidRules.turn_home(6, 0, 0, stay, stay + 60.0, true, def, day), "", "its time at the nest is up")
	assert_ne(RaidRules.turn_home(6, 0, 0, INF, stay * 2.0, true, def, day), "", "never got there: home after twice the time")


func _raider(pos: Vector3, nest: Vector3) -> Creature:
	var c := _sim.spawn(HumanDef.by_id(&"footman"), 1.0, pos, 3)
	c.raid = 1
	c.raid_nest = 9
	c.raid_to = nest
	c.home = nest
	return c


func _d(id: int, pos: Vector3, ranks: Dictionary = {}, egg: bool = false) -> Dictionary:
	var e := {"id": id, "position": pos, "length": 0.5 if egg else 2.4, "egg": egg, "raid_only": egg}
	if not ranks.is_empty():
		e["raid"] = ranks
	return e


func test_raider_targets_eggs_then_mate_then_player() -> void:
	var nest := Vector3(200.0, 17.0, 0.0)
	var c := _raider(Vector3(150.0, 17.0, 0.0), nest)
	var player := _d(1, nest + Vector3(-3.0, 0.0, 0.0), {9: RaidRules.RANK_PLAYER})
	var mate := _d(2, nest + Vector3(5.0, 0.0, 0.0), {9: RaidRules.RANK_MATE})
	var egg := _d(3, nest + Vector3(1.0, 0.0, 0.0), {9: RaidRules.RANK_YOUNG}, true)
	var stranger := _d(4, Vector3(146.0, 17.0, 40.0))
	var all: Array[Dictionary] = [player, mate, egg, stranger]
	var s := _sim._sense(c, all, [], {}, {})
	assert_true(s.raid_target)
	assert_eq(s.dragon_id, 3, "the egg first, though the player is nearer")
	all = [player, mate, stranger]
	s = _sim._sense(c, all, [], {}, {})
	assert_eq(s.dragon_id, 2, "then the mate")
	all = [player, stranger]
	s = _sim._sense(c, all, [], {}, {})
	assert_eq(s.dragon_id, 1, "then the nest's player")
	all = [_d(1, nest + Vector3(RaidRules.AREA + 5.0, 0.0, 0.0), {9: RaidRules.RANK_PLAYER}), stranger]
	s = _sim._sense(c, all, [], {}, {})
	assert_false(s.raid_target, "a player far from the nest is no target")
	assert_eq(s.dragon_dist, INF, "and a stranger 40 m off is left alone")
	all = [_d(4, c.position + Vector3(3.0, 0.0, 0.0))]
	s = _sim._sense(c, all, [], {}, {})
	assert_eq(s.dragon_id, 4, "a dragon right by it is fought")
	var other := _sim.spawn(HumanDef.by_id(&"footman"), 1.0, nest + Vector3(2.0, 0.0, 0.0), 5)
	all = [egg]
	s = _sim._sense(other, all, [], {}, {})
	assert_eq(s.dragon_dist, INF, "a human not on the raid does not see the egg")
	c.raid_home = true
	all = [egg]
	s = _sim._sense(c, all, [], {}, {})
	assert_false(s.raid_target, "going home it leaves them be")


func test_raider_marches_to_the_nest_and_strikes_the_egg() -> void:
	var nest := Vector3(60.0, 17.0, 0.0)
	var c := _raider(Vector3(45.0, 17.0, 0.0), nest)
	var s := CreatureSenses.new()
	HumanBrain.think(c, s, 0.25)
	assert_eq(c.state, Creature.State.PATROL, "nothing seen: it marches")
	assert_gt(c.want_dir.x, 0.9, "toward the nest")
	assert_almost_eq(c.want_speed, c.def.run_speed, 0.001, "at a run")
	var egg: Array[Dictionary] = [_d(3, nest + Vector3(1.0, 0.0, 0.0), {9: RaidRules.RANK_YOUNG}, true)]
	var hits := 0.0
	for i in 200:
		for e in _sim.step(0.1, [Vector3(60.0, 17.0, 20.0)] as Array[Vector3], egg, []):
			if e["type"] == "bite_dragon" and e["dragon"] == 3:
				hits += float(e["damage"])
	assert_gt(hits, 0.0, "it reaches the egg and strikes it")
	c.raid_home = true
	c.castle = _site.id
	c.position = nest
	var home := CreatureSenses.new()
	home.castle = _site
	HumanBrain.think(c, home, 0.25)
	assert_eq(c.state, Creature.State.PATROL)
	assert_lt(c.want_dir.x, -0.5, "going home: back toward its home castle")


func test_send_raid_keeps_counts_and_survives_folding() -> void:
	var g := _service.garrison_of(_site)
	var left := g.humans_left()
	var nest := Vector3(300.0, 17.0, 0.0)
	var men := _service.send_raid(_site, 4, 9, nest, 7)
	assert_eq(men.size(), 7)
	assert_eq(g.humans_left(), left, "they count in the garrison as before")
	for c in men:
		assert_eq(c.raid, 4)
		assert_eq(c.castle, _site.id)
		assert_eq(c.raid_to, nest)
		assert_true(_site.covers(c.position.x, c.position.z), "it sets off from the yard side of the gate")
	assert_eq(_service.live_of(_site.id).size(), 7)
	# Nobody near the castle: the garrison folds, the raiders stay out.
	_service.update([Vector3(5000.0, 0.0, 0.0)] as Array[Vector3])
	assert_eq(_raiders().size(), 7, "folding the castle leaves the raiders")
	# A player comes to the castle: the rest spawn, the raiders are not doubled.
	_service.update([Vector3(0.0, 20.0, 100.0)] as Array[Vector3])
	var humans := 0
	for c: Creature in _sim.creatures.values():
		if c.castle == _site.id and c.def is HumanDef:
			humans += 1
	assert_eq(humans, g.humans_left(), "the castle's people, raiders among them, once each")
	# A raider dies: one fewer.
	_sim.damage(men[0].id, 1.0e6)
	_service.died(men[0])
	assert_eq(g.humans_left(), left - 1)
	# One comes home: back in the courtyard, a garrison man again.
	_service.home_from_raid(_site, men[1])
	assert_eq(men[1].raid, 0)
	assert_true(_site.covers(men[1].home.x, men[1].home.z), "its home is a courtyard spot again")
	# One folds back at once.
	_service.fold_raider(men[2])
	assert_false(_sim.creatures.has(men[2].id))
	assert_eq(g.humans_left(), left - 1, "folded back, not dead")
	# The castle emptied by the console: the raiders go too.
	_service.empty(_site)
	assert_eq(_raiders().size(), 0)


func test_send_raid_takes_free_live_men_first_and_horses_for_riders() -> void:
	_service.update([Vector3(0.0, 20.0, 100.0)] as Array[Vector3])
	var g := _service.garrison_of(_site)
	var live_before := _service.live_count()
	var men := _service.send_raid(_site, 5, 9, Vector3(300.0, 17.0, 0.0), g.humans_left())
	assert_eq(_service.live_count(), live_before, "everyone was live: nobody new")
	var crew := 0
	var mounted := 0
	for c in men:
		crew += 1 if c.post_of != 0 else 0
		mounted += 1 if c.mount_id != 0 else 0
	assert_eq(crew, 0, "catapult crews stay")
	assert_gt(mounted, 0, "riders ride")
	for c in men:
		if c.mount_id != 0:
			assert_eq(_sim.get_creature(c.mount_id).raid, 5, "its horse is on the raid too")

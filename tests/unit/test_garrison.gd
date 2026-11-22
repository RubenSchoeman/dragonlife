extends GutTest
## CastleGarrison counts and GarrisonService: spawn near players, fold back
## far away, deaths lower the count, the live cap goes to the nearest
## castles. See docs/design/humans.md, "Garrison".


class CastleTerrain:
	extends CreatureTerrain
	var ground := CastleGround.new()

	func sample(x: float, z: float) -> Vector2:
		return Vector2(ground.height_at(x, z, 17.0), 0.0)


var _sim: FaunaSim
var _service: GarrisonService


func _site(id: StringName, centre: Vector3, style: StringName = &"castle") -> CastleSite:
	var s := CastleSite.new()
	s.def = CastleDef.by_id(style)
	s.id = id
	s.footprint = s.def.footprint
	s.layout_seed = hash(id)
	s.centre = Vector3(centre.x, 20.0, centre.z)
	s.base = 20.0
	s.ground_high = 19.7
	s.ground_low = 17.0
	s.yaw = 0.4
	return s


func _add(site: CastleSite) -> CastleSite:
	_service.extra.append(site)
	(_sim.terrain as CastleTerrain).ground.extra.append(site)
	return site


func before_each() -> void:
	_sim = FaunaSim.new(CastleTerrain.new())
	_sim.castles = func(id: StringName) -> CastleSite: return _service.find(id)
	_service = GarrisonService.new(_sim)


func _humans_of(id: StringName) -> Array[Creature]:
	var out: Array[Creature] = []
	for c: Creature in _sim.creatures.values():
		if c.castle == id:
			out.append(c)
	return out


func test_counts() -> void:
	var g := CastleGarrison.of(_site(&"a", Vector3.ZERO))
	assert_eq(g.full, {&"archer": 6, &"footman": 10, &"horse_archer": 2, &"knight": 2, &"rider": 2, &"catapult": 2, &"horse": 8}, "the style's catapults and stable count as roles")
	assert_eq(g.total(), 32)
	assert_false(g.differs())
	assert_eq(g.roles()[0], &"catapult", "catapults first (their crews are footmen)")
	assert_eq(g.roles()[1], &"footman", "then footmen")
	assert_eq(g.roles()[-1], &"horse", "horses last")
	assert_eq(g.roles()[-2], &"knight", "knights last of the people (highest regrow_rank)")
	var riders := g.roles().find(&"rider")
	assert_gt(riders, g.roles().find(&"archer"), "riders after the men on foot")
	assert_lt(riders, g.roles().find(&"knight"))
	g.died(&"horse")
	assert_almost_eq(g.lost(), 0.0, 0.0001, "a dead horse is no loss to morale")
	g.fill()
	g.died(&"footman")
	g.died(&"nobody")
	assert_eq(g.count(&"footman"), 9)
	assert_true(g.differs())
	assert_almost_eq(g.lost(), 1.0 / 24.0, 0.0001)
	for i in 20:
		for role: StringName in [&"footman", &"archer", &"knight", &"catapult", &"rider", &"horse_archer"]:
			g.died(role)
	assert_true(g.is_empty(), "all its people dead, the horses left: empty")
	assert_true(g.check_cleared() and g.is_cleared(), "no farms: cleared")
	assert_almost_eq(g.lost(), 1.0, 0.0001)
	g.empty()
	assert_true(g.is_cleared())
	g.fill()
	assert_eq(g.total(), 32)
	assert_eq(CastleGarrison.of(_site(&"f", Vector3.ZERO, &"fort")).full.has(&"catapult"), false, "a fort has none")
	g.died(&"archer")
	assert_true(g.describe().contains("archer 5/6"), g.describe())
	g.from_save({"garrison": {"footman": 3}})
	assert_eq(g.count(&"horse"), 8, "a save from before stables: a full stable")


func test_spawns_near_a_player_and_folds_far_away() -> void:
	var s := _add(_site(&"a", Vector3.ZERO))
	_service.update([Vector3(700, 0, 0)])
	assert_eq(_sim.creatures.size(), 0, "700 m away: not yet")
	_service.update([Vector3(500, 0, 0)])
	var men := _humans_of(&"a")
	assert_eq(men.size(), 32, "10 footmen, 6 archers, 2 riders, 2 horse archers, 2 knights, 2 catapults and 8 horses")
	var census := _sim.census()
	assert_eq(census.get(&"footman", 0), 10)
	assert_eq(census.get(&"archer", 0), 6)
	assert_eq(census.get(&"catapult", 0), 2)
	assert_eq(census.get(&"horse", 0), 8)
	assert_eq(census.get(&"knight", 0), 2)
	assert_eq(census.get(&"rider", 0), 2)
	assert_eq(census.get(&"horse_archer", 0), 2)
	var herd := -1
	for c in men:
		assert_true(s.covers(c.position.x, c.position.z), "%s inside the castle" % c.describe())
		var top := c.position.y - s.base
		if c.mount_id != 0:
			var partner := _sim.get_creature(c.mount_id)
			assert_not_null(partner, "%s has its partner" % c.describe())
			if c.def is HumanDef:
				assert_true((c.def as HumanDef).mounted, "only mounted roles ride")
				assert_almost_eq(top, c.position.y - s.base, 0.01)
				assert_gt(top, 1.0, "%s sits in the saddle" % c.describe())
				assert_eq(partner.castle, s.id, "its horse is the castle's")
			else:
				assert_almost_eq(top, 0.0, 0.01, "a ridden horse in the courtyard")
		elif c.def.id == &"horse":
			assert_almost_eq(top, 0.0, 0.01, "horses in the courtyard")
			var local := s.transform().affine_inverse() * c.position
			var stall := false
			for n in s.def.stable:
				stall = stall or Vector2(local.x, local.z).distance_to(Vector2(TameBrain.stall(s.layout(), n).x, TameBrain.stall(s.layout(), n).z)) < 0.01
			assert_true(stall, "%s at a stall" % c.describe())
			if herd == -1:
				herd = c.group
			assert_eq(c.group, herd, "the stable is one herd")
			for m in men:
				if m.def is HumanDef:
					assert_ne(m.group, c.group, "not the men's group")
					break
		elif c.def.id == &"footman" or c.def.id == &"catapult":
			assert_almost_eq(top, 0.0, 0.01, "footmen and catapults in the courtyard")
		else:
			assert_almost_eq(top, s.def.wall_height, 0.01, "archers on the walls")
	_service.update([Vector3(800, 0, 0)])
	assert_eq(_sim.creatures.size(), 32, "800 m: they stay (no flicker)")
	_service.update([Vector3(1000, 0, 0)])
	assert_eq(_sim.creatures.size(), 0, "1 km: folded back")
	assert_eq(_service.garrison_of(s).total(), 32, "the counts are kept")


func test_deaths_lower_the_count_and_stay() -> void:
	var s := _add(_site(&"a", Vector3.ZERO))
	_service.update([Vector3(100, 0, 0)])
	var men := _humans_of(&"a")
	var killed := 0
	for c in men:
		if c.def.id == &"footman" and killed < 3:
			_sim.damage(c.id, 1000.0, -1)
			killed += 1
	for e in _sim.take_events():
		if e["type"] == "died":
			assert_true(_service.died(e["creature"]), "a garrison death")
	assert_eq(_service.garrison_of(s).count(&"footman"), 7)
	assert_almost_eq(float(_sim.castle_losses[&"a"]), 3.0 / 24.0, 0.0001, "the castle's losses reach the brains")
	_service.update([Vector3(100, 0, 0)])
	assert_eq(_humans_of(&"a").size(), 29, "the dead are not replaced")
	_service.update([Vector3(5000, 0, 0)])
	_service.update([Vector3(100, 0, 0)])
	assert_eq(_sim.census().get(&"footman", 0), 7, "come back: still seven footmen")
	var stranger := _sim.spawn(HumanDef.by_id(&"footman"), 1.0, s.centre)
	stranger.castle = &"a"
	assert_false(_service.died(stranger), "a human made by a command is not of the garrison")


func test_the_cap_goes_to_the_nearest_castles() -> void:
	for i in 5:
		_add(_site(StringName("c%d" % i), Vector3(i * 100.0, 0, 0)))
	_service.update([Vector3(-50, 0, 0)])
	assert_eq(_service.live_count(), GarrisonService.CAP)
	assert_eq(_humans_of(&"c0").size(), 32)
	assert_eq(_humans_of(&"c1").size(), GarrisonService.CAP - 32, "the second gets what is left")
	assert_eq(_sim.census().get(&"footman", 0), 20, "people before the stable's horses")
	assert_eq(_sim.census().get(&"knight", 0), 3, "knights come last: the second castle runs out of room for one")
	assert_eq(_humans_of(&"c2").size(), 0)
	assert_eq(_humans_of(&"c3").size(), 0)


func test_fill_and_empty() -> void:
	var s := _add(_site(&"a", Vector3.ZERO, &"fort"))
	_service.update([Vector3.ZERO])
	assert_eq(_humans_of(&"a").size(), 17, "12 people (3 of them riding) and 5 horses")
	_service.empty(s)
	assert_eq(_sim.creatures.size(), 0)
	_service.update([Vector3.ZERO])
	assert_eq(_sim.creatures.size(), 0, "a cleared castle stays empty")
	_service.fill(s)
	_service.update([Vector3.ZERO])
	assert_eq(_humans_of(&"a").size(), 17)
	_service.enabled = false
	_service.update([Vector3(5000, 0, 0)])
	_service.update([Vector3.ZERO])
	assert_eq(_sim.creatures.size(), 0, "switched off: none spawn")


func test_garrison_keeps_to_its_posts() -> void:
	var s := _add(_site(&"a", Vector3.ZERO))
	_service.update([Vector3(400, 0, 0)])
	for i in 300:
		_sim.step(0.1, [Vector3(400, 0, 0)], [], [])
	for c in _humans_of(&"a"):
		assert_true(s.covers(c.position.x, c.position.z), "%s stays in" % c.describe())
		if c.def.id == &"archer":
			assert_almost_eq(c.position.y - s.base, s.def.wall_height, 0.01, "%s stays on the wall" % c.describe())
		elif MountRules.is_rider(c):
			assert_almost_eq(c.position.y, MountRules.saddle(_sim.get_creature(c.mount_id)).y, 0.01, "%s rides the courtyard" % c.describe())
		else:
			assert_almost_eq(c.position.y, s.base, 0.01, "%s walks the courtyard" % c.describe())


func test_save_keeps_only_changed_castles() -> void:
	var a := _add(_site(&"a", Vector3.ZERO))
	var b := _add(_site(&"b", Vector3(3000, 0, 0), &"fort"))
	_service.garrison_of(a).died(&"footman")
	_service.garrison_of(a).died(&"archer")
	_service.garrison_of(b)
	var saved := _service.to_save()
	assert_eq(saved, {"a": {"garrison": {"archer": 5, "footman": 9, "horse_archer": 2, "knight": 2, "rider": 2, "catapult": 2, "horse": 8}}}, "only the changed castle")
	# A new server: the record waits until the castle is looked at.
	var sim2 := FaunaSim.new(CastleTerrain.new())
	var other := GarrisonService.new(sim2)
	other.extra.append(a)
	other.from_save(JSON.parse_string(JSON.stringify(saved)))
	assert_eq(other.to_save(), saved, "an untouched record is saved again as it was")
	var g := other.garrison_of(a)
	assert_eq(g.count(&"footman"), 9)
	assert_eq(g.count(&"archer"), 5)
	assert_almost_eq(float(sim2.castle_losses[&"a"]), 2.0 / 24.0, 0.0001)
	# Bad numbers and roles the style no longer has.
	var h := CastleGarrison.of(a)
	h.from_save({"garrison": {"footman": 99, "archer": -3, "dragon": 4}})
	assert_eq(h.count(&"footman"), 10)
	assert_eq(h.count(&"archer"), 0)
	assert_false(h.left.has(&"dragon"))
	var v := h.version
	h.died(&"footman")
	assert_eq(h.version, v + 1, "a change bumps the version (sync)")


func _riders_of(id: StringName) -> Array[Creature]:
	var out: Array[Creature] = []
	for c in _humans_of(id):
		if c.def is HumanDef and (c.def as HumanDef).mounted:
			out.append(c)
	return out


func test_cavalry_takes_the_stables_horses() -> void:
	var s := _add(_site(&"a", Vector3.ZERO, &"fort"))
	_service.update([Vector3.ZERO])
	var riders := _riders_of(&"a")
	assert_eq(riders.size(), 3, "2 riders and a knight")
	var stalls := 0
	for c in _humans_of(&"a"):
		if c.def.id == CastleGarrison.HORSE and c.mount_id == 0:
			stalls += 1
			var local := s.transform().affine_inverse() * c.position
			var at := false
			for n in 2:
				var st := TameBrain.stall(s.layout(), n)
				at = at or Vector2(local.x, local.z).distance_to(Vector2(st.x, st.z)) < 0.01
			assert_true(at, "%s at one of the first stalls" % c.describe())
	assert_eq(stalls, 2, "5 horses: 3 ridden, 2 in the stable")
	for c in riders:
		assert_ne(c.mount_id, 0, "%s rides" % c.describe())
	assert_ne(riders[0].position, riders[1].position, "not on one spot")
	# Only one horse left: the second rider goes on foot.
	_service.update([Vector3(5000, 0, 0)])
	var g := _service.garrison_of(s)
	for i in 4:
		g.died(CastleGarrison.HORSE)
	_service.update([Vector3.ZERO])
	riders = _riders_of(&"a")
	var mounted := 0
	for c in riders:
		mounted += 1 if c.mount_id != 0 else 0
	assert_eq(riders.size(), 3)
	assert_eq(mounted, 1, "one horse, one rider on it, the others on foot")
	assert_eq(_sim.census().get(&"horse", 0), 1, "no horse left in the stable")


func test_a_riderless_horse_leaves_the_castle() -> void:
	var s := _add(_site(&"a", Vector3.ZERO, &"fort"))
	_service.update([Vector3.ZERO])
	var rider: Creature = _riders_of(&"a").filter(func(c: Creature) -> bool: return c.def.id == &"rider")[0]
	var horse := _sim.get_creature(rider.mount_id)
	_sim.damage(rider.id, 1000.0, -1)
	for e in _sim.take_events():
		if e["type"] == "died":
			assert_true(_service.died(e["creature"]), "a garrison death")
	var g := _service.garrison_of(s)
	assert_eq(g.count(&"rider"), 1)
	assert_eq(horse.castle, &"", "its horse went wild")
	_service.update([Vector3.ZERO])
	assert_false(_service.live_of(&"a").has(horse.id), "and left the castle's live list")
	assert_eq(g.count(CastleGarrison.HORSE), 4, "the stable lost it")
	assert_true(_sim.creatures.has(horse.id), "it lives on, wild")
	_service.update([Vector3(5000, 0, 0)])
	assert_true(_sim.creatures.has(horse.id), "folding the castle does not take a wild horse")
	_service.update([Vector3.ZERO])
	assert_eq(g.count(CastleGarrison.HORSE), 4, "still four")
	# A runaway killed before the next update is counted once.
	var r2 := _riders_of(&"a")
	for c in r2:
		if c.mount_id != 0:
			var h2 := _sim.get_creature(c.mount_id)
			_sim.damage(c.id, 1000.0, -1)
			_sim.damage(h2.id, 1000.0, -1)
			for e in _sim.take_events():
				if e["type"] == "died":
					assert_true(_service.died(e["creature"]), "both of the garrison")
			assert_eq(g.count(CastleGarrison.HORSE), 3, "the runaway counted once")
			_service.update([Vector3.ZERO])
			assert_eq(g.count(CastleGarrison.HORSE), 3, "and not again")
			break


func test_cavalry_rides_out_of_the_gate() -> void:
	# Several layouts of both styles: a dragon 60 m out of the gate; every
	# mounted man gets out (round the keep, through the gate at a trot),
	# riders strike it, horse archers shoot it from outside the walls,
	# knights charge it (a lance strike outside the walls).
	for style: StringName in [&"fort", &"castle"]:
		for k in 3:
			before_each()
			var s := _site(StringName("s%d" % k), Vector3.ZERO, style)
			s.layout_seed = hash(k * 7 + 1)
			s.yaw = 0.4 * k
			_add(s)
			_service.update([Vector3.ZERO])
			var gate := HumanBrain.gate_point(s, 60.0)
			gate.y = 17.0
			var dragons: Array[Dictionary] = [{"id": 1, "position": gate, "length": 3.2, "centre": gate + Vector3.UP, "velocity": Vector3.ZERO}]
			var viewers: Array[Vector3] = [gate]
			var riders := _riders_of(s.id)
			var done := {}
			for i in 400:
				var struck := {}
				for e in _sim.step(0.1, viewers, dragons, [] as Array[Dictionary]):
					if e["type"] == "bite_dragon":
						struck[(e["creature"] as Creature).id] = true
				_sim.take_events()
				for c in riders:
					if (c.state in [Creature.State.ATTACK, Creature.State.SHOOT] or struck.has(c.id)) and not s.covers(c.position.x, c.position.z):
						done[c.id] = true
				if done.size() == riders.size():
					break
			for c in riders:
				assert_true(done.has(c.id), "%s %d: %s rides out and fights" % [style, k, c.describe()])
				assert_ne(c.mount_id, 0, "still mounted")


func test_riders_chase_farther() -> void:
	var c := Creature.new(1, HumanDef.by_id(&"rider"), 1.0, Vector3.ZERO)
	assert_eq(HumanBrain.leash(c), HumanBrain.LEASH, "on foot: the usual leash")
	c.mount_id = 2
	assert_eq(HumanBrain.leash(c), HumanBrain.MOUNTED_LEASH)
	assert_gt(HumanBrain.MOUNTED_LEASH, 300.0)
	var s := CreatureSenses.new()
	s.dragon_dist = 100.0
	s.dragon_length = 3.0
	s.dragon_pos = Vector3(350, 0, 0)
	c.position = Vector3(250, 0, 0)
	assert_true(HumanBrain.sees(c, s), "350 m from home, mounted: still its business")
	c.mount_id = 0
	assert_false(HumanBrain.sees(c, s), "on foot: not")


func test_castles_json_in_the_world_save() -> void:
	const DIR := "user://test_saves/castles"
	if DirAccess.dir_exists_absolute(DIR):
		for old in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(old))
	var s := WorldSave.new(DIR)
	s.castles = {"4_-2": {"garrison": {"footman": 3, "archer": 0}}}
	assert_eq(s.write(), OK)
	var r := WorldSave.read(DIR)
	assert_false(r.has("error"), str(r.get("error")))
	var back: WorldSave = r["save"]
	assert_eq(int(back.castles["4_-2"]["garrison"]["footman"]), 3)
	assert_string_contains(back.describe(), "1 castles changed")
	# A save from before Phase 16: no castles.json, every castle full.
	DirAccess.remove_absolute(DIR.path_join("castles.json"))
	r = WorldSave.read(DIR)
	assert_false(r.has("error"), str(r.get("error")))
	assert_true((r["save"] as WorldSave).castles.is_empty())
	var f := FileAccess.open(DIR.path_join("castles.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"format": SaveMigrations.current("castles") + 1, "castles": {}}))
	f.close()
	assert_true(WorldSave.read(DIR).has("error"), "a newer game's castles.json is refused")
	for file in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(file))


func _kill_all_humans(id: StringName) -> int:
	var n := 0
	for c in _humans_of(id):
		if c.def is HumanDef:
			_sim.damage(c.id, 1.0e6, -1)
			n += 1
	for e in _sim.take_events():
		if e["type"] == "died":
			_service.died(e["creature"])
	return n


func test_cleared_when_every_human_is_dead() -> void:
	var s := _add(_site(&"a", Vector3.ZERO))
	_service.update([Vector3.ZERO])
	var g := _service.garrison_of(s)
	assert_false(g.is_cleared())
	# Kill all but one: still held.
	var men: Array[Creature] = []
	for c in _humans_of(&"a"):
		if c.def is HumanDef:
			men.append(c)
	for c in men.slice(1):
		_sim.damage(c.id, 1.0e6, -1)
	for e in _sim.take_events():
		if e["type"] == "died":
			_service.died(e["creature"])
	assert_false(g.is_cleared(), "one man holds it")
	assert_true(_service.take_cleared().is_empty())
	_sim.damage(men[0].id, 1.0e6, -1)
	for e in _sim.take_events():
		if e["type"] == "died":
			_service.died(e["creature"])
	assert_true(g.cleared, "the last one dead: cleared")
	assert_eq(_service.take_cleared(), [&"a"] as Array[StringName], "told once")
	assert_true(_service.take_cleared().is_empty(), "and only once")
	assert_eq(g.humans_left(), 0)
	assert_eq(g.count(CastleGarrison.HORSE), 0, "the stable's horses ran off")
	assert_eq(g.count(CastleGarrison.CATAPULT), 2, "the catapults stand, without crew")
	for c: Creature in _sim.creatures.values():
		if c.def.id == &"horse":
			assert_eq(c.castle, &"", "%s is wild" % c.describe())
	assert_true(_service.garrison_of(s).differs())
	# Saved and loaded: still a ruin.
	var saved := _service.to_save()
	assert_eq(saved["a"].get("cleared", false), true)
	var other := GarrisonService.new(FaunaSim.new(CastleTerrain.new()))
	other.extra.append(s)
	other.from_save(JSON.parse_string(JSON.stringify(saved)))
	var g2 := other.garrison_of(s)
	assert_true(g2.cleared, "loaded cleared")
	assert_eq(g2.humans_left(), 0)
	# A cleared record whose counts say otherwise (a role added later).
	var h := CastleGarrison.of(s)
	h.from_save({"garrison": {"footman": 4}, "cleared": true})
	assert_true(h.cleared)
	assert_eq(h.humans_left(), 0, "nobody comes back")
	assert_eq(h.count(CastleGarrison.CATAPULT), 2)


func test_catapults_and_horses_do_not_hold_a_castle() -> void:
	var g := CastleGarrison.of(_site(&"a", Vector3.ZERO))
	for role in g.roles():
		if HumanDef.by_id(role) != null:
			for i in g.count(role):
				g.died(role)
	assert_true(g.check_cleared(), "humans gone: cleared, catapults and horses or not")
	assert_false(g.check_cleared(), "once")
	g.fill()
	assert_false(g.is_cleared(), "`fill` takes it back (console)")
	g.empty()
	assert_true(g.cleared, "`empty` clears it")


func test_drop_unspawned_then_kill() -> void:
	# More castles than the cap allows: the second is only part spawned.
	_add(_site(&"c0", Vector3.ZERO))
	var s1 := _add(_site(&"c1", Vector3(100, 0, 0)))
	_service.update([Vector3(-50, 0, 0)])
	var g := _service.garrison_of(s1)
	assert_true(g.humans_left() > _humans_of(&"c1").filter(func(c: Creature) -> bool: return c.def is HumanDef).size(), "some not spawned")
	assert_true(_service.drop_unspawned(s1) > 0)
	_kill_all_humans(&"c1")
	assert_true(g.cleared)
	assert_eq(_service.take_cleared(), [&"c1"] as Array[StringName])


## Kills `n` of `role` off the counts (not live).
func _lose(g: CastleGarrison, role: StringName, n: int) -> void:
	for i in n:
		g.died(role)


func test_regrowth_one_a_day_per_group() -> void:
	var g := CastleGarrison.of(_site(&"a", Vector3.ZERO, &"fort"))
	assert_false(g.regrowing(), "full: nothing to regrow")
	assert_true(g.grow(3.0).is_empty())
	# Leave 5 humans: 2 groups, 2 a day.
	var lost := g.humans_left() - 5
	for role in g.roles():
		if HumanDef.by_id(role) != null:
			var n := mini(g.count(role), lost)
			_lose(g, role, n)
			lost -= n
	assert_eq(g.humans_left(), 5)
	assert_eq(g.groups(), 2)
	assert_true(g.regrowing())
	assert_true(g.grow(0.4).is_empty(), "0.8 of a human: nobody yet")
	assert_almost_eq(g.regrow, 0.8, 0.0001)
	var added := g.grow(0.1)
	assert_eq(added.size(), 1, "the half day's first human")
	assert_eq(g.humans_left(), 6)
	assert_almost_eq(g.regrow, 0.0, 0.0001)
	# Still 2 groups up to 8: two more in a day.
	added = g.grow(1.0)
	assert_eq(g.humans_left(), 8, "2 a day while 2 groups survive")
	assert_eq(g.groups(), 2)


func test_regrowth_order_knights_last_and_horses() -> void:
	var g := CastleGarrison.of(_site(&"a", Vector3.ZERO))
	# Everyone lost but one footman; the stable is empty too.
	for role in g.roles():
		if role != CastleGarrison.CATAPULT:
			_lose(g, role, g.count(role))
	g.left[&"footman"] = 1
	_lose(g, CastleGarrison.CATAPULT, 1)
	var order: Array[StringName] = []
	for i in 200:
		order.append_array(g.grow(1.0))
		if not g.regrowing():
			break
	assert_false(g.regrowing(), "back to full")
	for role in g.full:
		if role != CastleGarrison.CATAPULT:
			assert_eq(g.count(role), int(g.full[role]), "%s full" % role)
	assert_eq(g.count(CastleGarrison.CATAPULT), 1, "catapults do not regrow")
	var first_knight := order.find(&"knight")
	assert_true(first_knight >= 0)
	for i in first_knight:
		var h := HumanDef.by_id(order[i])
		if h != null:
			assert_true(h.regrow_rank <= HumanDef.by_id(&"knight").regrow_rank)
	for r in order.slice(first_knight):
		var h := HumanDef.by_id(r)
		assert_true(h == null or r == &"knight", "only knights (and their horses) after the first knight: %s" % r)
	var horse_i := order.find(CastleGarrison.HORSE)
	assert_true(horse_i > 0 and HumanDef.by_id(order[horse_i - 1]).mounted, "a mounted man brings a horse")


func test_no_regrowth_when_cleared_and_save() -> void:
	var s := _site(&"a", Vector3.ZERO, &"fort")
	var g := CastleGarrison.of(s)
	g.empty()
	assert_false(g.regrowing())
	assert_true(g.grow(10.0).is_empty(), "a ruin for good")
	g.fill()
	_lose(g, &"footman", 2)
	g.grow(0.25)
	assert_true(g.regrow > 0.0)
	var rec: Dictionary = JSON.parse_string(JSON.stringify(g.to_save()))
	assert_true(rec.has("regrow"))
	var h := CastleGarrison.of(s)
	h.from_save(rec)
	assert_almost_eq(h.regrow, g.regrow, 0.001, "the regrowth clock is saved")
	assert_eq(h.count(&"footman"), g.count(&"footman"))
	# Through the service (castles.json), and regrown while not looked at.
	_add(s)
	var svc := GarrisonService.new(FaunaSim.new(CastleTerrain.new()))
	svc.extra.append(s)
	svc.from_save({"a": rec})
	var out := svc.regrow(1.0)
	assert_true(out.has(&"a"), "a saved castle regrows before anyone comes")
	assert_eq(svc.garrison_of(s).count(&"footman"), int(svc.garrison_of(s).full[&"footman"]))


func test_regrown_humans_spawn_near_a_player() -> void:
	var s := _add(_site(&"a", Vector3.ZERO, &"fort"))
	_service.update([Vector3.ZERO])
	var men := _humans_of(&"a").filter(func(c: Creature) -> bool: return c.def is HumanDef)
	var before := men.size()
	for c: Creature in men.slice(0, 3):
		_sim.damage(c.id, 1.0e6, -1)
	for e in _sim.take_events():
		if e["type"] == "died":
			_service.died(e["creature"])
	_service.regrow(1.0)
	_service.update([Vector3.ZERO])
	men = _humans_of(&"a").filter(func(c: Creature) -> bool: return c.def is HumanDef)
	assert_eq(men.size(), before, "a day later the three are back")
	assert_eq(_service.garrison_of(s).humans_left(), before)

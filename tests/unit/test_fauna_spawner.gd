extends GutTest
## FaunaSpawner: deterministic quotas, filling and emptying cells round
## players, losses that regrow.


## Dry flat land west of x = 1000, deep water east of it.
class HalfSea:
	extends CreatureTerrain
	func sample(x: float, _z: float) -> Vector2:
		return Vector2(-10.0, 10.0) if x > 1000.0 else Vector2(5.0, 0.0)


var _plains: BiomeDef


func _spawner() -> FaunaSpawner:
	_plains = ContentRegistry.get_def("biomes", &"plains") as BiomeDef
	var faunas: Array[FaunaDef] = []
	faunas.assign(ContentRegistry.all("fauna"))
	return FaunaSpawner.new(1, faunas, func(_x: float, _z: float) -> BiomeDef: return _plains, HalfSea.new())


func test_quota_is_deterministic_and_follows_habitats() -> void:
	var sp := _spawner()
	var total := {}
	for x in 20:
		for z in 20:
			var q := sp.quota(Vector2i(x, z))
			assert_eq(q, sp.quota(Vector2i(x, z)), "same cell, same quota")
			for id: StringName in q:
				total[id] = int(total.get(id, 0)) + int(q[id])
	assert_true(total.has(&"deer"), "deer live on the plains: %s" % [total])
	assert_false(total.has(&"goat"), "goats do not live on the plains")
	# 400 cells of 128 m = 6.55 km²; deer 40/km² in groups of 4.5 ≈ 58 groups.
	assert_between(int(total.get(&"deer", 0)), 35, 85)


func test_a_new_kind_does_not_reshuffle_the_others() -> void:
	var sp := _spawner()
	var fewer: Array[FaunaDef] = []
	for def: FaunaDef in sp.faunas:
		if def.id != &"leopard" and def.id != &"black_panther":
			fewer.append(def)
	var without := FaunaSpawner.new(1, fewer, func(_x: float, _z: float) -> BiomeDef: return _plains, HalfSea.new())
	for x in 10:
		for z in 10:
			var a := sp.quota(Vector2i(x, z))
			var b := without.quota(Vector2i(x, z))
			assert_eq(a.get(&"deer", 0), b.get(&"deer", 0), "the deer of cell %d,%d do not depend on the cats" % [x, z])
			assert_eq(a.get(&"rabbit", 0), b.get(&"rabbit", 0))


func test_fills_cells_round_a_player_and_empties_them_when_gone() -> void:
	var sp := _spawner()
	var sim := FaunaSim.new(HalfSea.new())
	var viewers: Array[Vector3] = [Vector3(0, 5, 0)]
	var spawned := sp.update(viewers, sim, 0.0)
	assert_gt(spawned, 0, "animals appear")
	assert_eq(sim.creatures.size(), spawned)
	for c: Creature in sim.creatures.values():
		assert_gt(Vector2(c.position.x, c.position.z).length(), FaunaSpawner.MIN_PLAYER_DISTANCE - c.def.group_radius, "not right next to the player")
		assert_lt(c.position.x, 1000.0 + 1.0, "land animals on land (%s)" % c.def.id)
	assert_eq(sp.update(viewers, sim, 1.0), 0, "full cells are not filled again")
	var away: Array[Vector3] = [Vector3(5000, 5, 5000)]
	sp.update(away, sim, 2.0)
	for c: Creature in sim.creatures.values():
		assert_lt(Vector2(c.position.x - 5000.0, c.position.z - 5000.0).length(), 700.0, "every animal round the old place went")


func test_fish_only_in_deep_water() -> void:
	var sp := _spawner()
	var sim := FaunaSim.new(HalfSea.new())
	var coast := ContentRegistry.get_def("biomes", &"coast") as BiomeDef
	sp.biome_at = func(x: float, _z: float) -> BiomeDef: return coast if x > 1000.0 else _plains
	var viewers: Array[Vector3] = []
	for i in 6:
		viewers.append(Vector3(1000, 0, i * 700.0))
	sp.update(viewers, sim, 0.0)
	var fish := 0
	for c: Creature in sim.creatures.values():
		if c.is_fish():
			fish += 1
			assert_gt(c.position.x, 1000.0, "fish in the sea")
			assert_lt(c.position.y, 0.0, "under the surface")
		else:
			assert_lt(c.position.x, 1000.0, "%s on land" % c.def.id)
	assert_gt(fish, 0, "fish in the sea next to the plains")


func test_killed_animals_are_missed_then_regrow() -> void:
	var sp := _spawner()
	var cell := Vector2i(3, 3)
	var sim := FaunaSim.new(HalfSea.new())
	var viewers: Array[Vector3] = [FaunaSpawner.centre_of(cell) + Vector3(0, 0, 250)]
	sp.update(viewers, sim, 0.0)
	var victim: Creature = null
	for c: Creature in sim.creatures.values():
		if c.cell == cell:
			victim = c
			break
	if victim == null:
		pass_test("no animal in this cell for this seed")
		return
	sp.record_death(victim, 10.0)
	sp.record_death(victim, 20.0)
	assert_eq(sp.lost(cell, victim.def.id, 30.0), 2)
	assert_eq(sp.lost(cell, victim.def.id, 10.0 + FaunaSpawner.REGROW_SECONDS + 1.0), 1, "one comes back per regrow time")
	assert_eq(sp.lost(cell, victim.def.id, 10.0 + 2.0 * FaunaSpawner.REGROW_SECONDS + 1.0), 0)
	# Refilled while two are missing: two fewer of that kind.
	var before := 0
	for c: Creature in sim.creatures.values():
		if c.cell == cell and c.def == victim.def:
			before += 1
	var far: Array[Vector3] = [Vector3(90000, 0, 90000)]
	sp.update(far, sim, 40.0)
	sp.update(viewers, sim, 41.0)
	var after := 0
	for c: Creature in sim.creatures.values():
		if c.cell == cell and c.def == victim.def:
			after += 1
	assert_eq(after, maxi(before - 2, 0))

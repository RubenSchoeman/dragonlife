extends GutTest
## Territories: where wild dragons live, from the seed alone; which of them
## should be in the game for where the players are.
## See docs/design/npc_dragons.md, "Wild dragons".

## Cells looked at: 21 x 21 round the world's middle (16 km across).
const SPAN := 10

var _shape: TerrainShape
var _biomes: BiomeSet
var _species: Array[DragonDef] = []
var _nests: Array[Vector2] = []
var _map: Territories
var _all: Array[Territory] = []


func before_all() -> void:
	_shape = TerrainShape.new(1)
	_biomes = BiomeSet.load_content()
	var sites := NestSites.new(_shape, _biomes)
	for id in ContentRegistry.ids(&"dragons"):
		var def := DragonDef.load_by_id(id)
		_species.append(def)
		if sites.site_of(def) != Vector2.INF:
			_nests.append(sites.site_of(def))
	_map = _new_map(_shape)
	var started := Time.get_ticks_usec()
	for x in range(-SPAN, SPAN + 1):
		for z in range(-SPAN, SPAN + 1):
			var t := _map.territory_of(Vector2i(x, z))
			if t != null:
				_all.append(t)
	gut.p("%d territories in %d cells, %.2f ms a cell" % [_all.size(), (SPAN * 2 + 1) ** 2,
			(Time.get_ticks_usec() - started) / 1000.0 / (SPAN * 2 + 1) ** 2])


func _new_map(shape: TerrainShape) -> Territories:
	return Territories.new(shape, _biomes, _species, _nests, GrowthRules.stages())


func test_cells() -> void:
	assert_eq(Territories.cell_of(Vector3(10.0, 50.0, -10.0)), Vector2i(0, -1))
	assert_eq(Territories.centre_of(Vector2i(0, -1)), Vector2(Territories.CELL * 0.5, -Territories.CELL * 0.5))


func test_some_cells_hold_a_dragon() -> void:
	var share := float(_all.size()) / (SPAN * 2 + 1) ** 2
	gut.p("share of cells with a dragon: %.2f" % share)
	assert_gt(share, 0.08, "enough wild dragons in the world")
	assert_lt(share, Territories.OCCUPIED + 0.05, "no more than the share of cells")


func test_lairs_are_good_ground_in_a_home_biome() -> void:
	for t in _all:
		var label := "cell %s" % t.cell
		assert_eq(Territories.cell_of(t.lair), t.cell, "%s: the lair lies in its cell" % label)
		assert_lte(Territories.centre_of(t.cell).distance_to(Vector2(t.lair.x, t.lair.z)), Territories.LAIR_SPREAD * sqrt(2.0) + 0.01, "%s: near the middle" % label)
		assert_almost_eq(t.lair.y, _shape.height_at(t.lair.x, t.lair.z), 0.001, "%s: on the ground" % label)
		assert_gte(t.lair.y, Territories.MIN_HEIGHT, "%s: dry" % label)
		assert_lte(NestSites.bump(_shape, Vector2(t.lair.x, t.lair.z)), Territories.MAX_BUMP, "%s: fairly flat" % label)
		assert_true(t.species.home_biomes.has(_biomes.biome_at(_shape, t.lair.x, t.lair.z).id), "%s: %s at home" % [label, t.species.id])
		assert_true(t.from_seed)
		for nest in _nests:
			assert_gte(nest.distance_to(Vector2(t.lair.x, t.lair.z)), Territories.NEST_CLEARANCE, "%s: clear of the nests" % label)


func test_every_species_and_stage_lives_somewhere() -> void:
	var species := {}
	var stages := {}
	for t in _all:
		species[t.species.id] = int(species.get(t.species.id, 0)) + 1
		assert_not_null(t.stage, "a stage from content")
		if t.stage != null:
			stages[t.stage.id] = int(stages.get(t.stage.id, 0)) + 1
	gut.p("species %s, stages %s" % [species, stages])
	for def in _species:
		assert_true(species.has(def.id), "wild %s dragons exist" % def.id)
	for id in Territories.STAGES:
		assert_true(stages.has(id), "wild %ss exist" % id)
	assert_gt(int(stages.get(&"adult", 0)), int(stages.get(&"juvenile", 0)), "more adults than juveniles")


func test_same_seed_same_territories_other_seed_others() -> void:
	var again := _new_map(TerrainShape.new(1))
	var other := _new_map(TerrainShape.new(7))
	var differ := 0
	for x in range(-4, 5):
		for z in range(-4, 5):
			var cell := Vector2i(x, z)
			var a := _map.territory_of(cell)
			var b := again.territory_of(cell)
			assert_eq(a == null, b == null, "cell %s" % cell)
			if a != null and b != null:
				assert_eq(a.lair, b.lair)
				assert_eq(a.species.id, b.species.id)
				assert_eq(a.stage.id, b.stage.id)
				assert_eq(a.brain_seed, b.brain_seed)
			var c := other.territory_of(cell)
			if (a == null) != (c == null) or (a != null and a.lair != c.lair):
				differ += 1
	assert_gt(differ, 10, "another world has other territories")


func test_no_lair_near_a_nest() -> void:
	# With a nest on its lair the territory is gone.
	var t := _all[0]
	var nests: Array[Vector2] = [Vector2(t.lair.x + 100.0, t.lair.z)]
	var map := Territories.new(_shape, _biomes, _species, nests, GrowthRules.stages())
	assert_null(map.territory_of(t.cell))


func test_nearest() -> void:
	var t := _all[0]
	assert_eq(_map.nearest(t.lair + Vector3(20.0, 0.0, 0.0)), t)
	assert_null(_map.nearest(t.lair + Vector3(20.0, 0.0, 0.0), 10.0), "none that near")


func test_spawn_near_a_viewer_only() -> void:
	var t := _all[0]
	var near: Array[Vector3] = [t.lair + Vector3(Territories.SPAWN_RADIUS - 5.0, 80.0, 0.0)]
	var far: Array[Vector3] = [t.lair + Vector3(Territories.SPAWN_RADIUS + 5.0, 0.0, 0.0)]
	assert_true(_map.to_spawn(near, {}, 6).has(t), "within the spawn radius (height does not count)")
	assert_false(_map.to_spawn(far, {}, 6).has(t), "not beyond it")
	assert_false(_map.to_spawn(near, {t.cell: 5}, 6).has(t), "not when its dragon lives")
	assert_false(_map.to_spawn(near, {}, 6, func(cell: Vector2i) -> bool: return cell == t.cell).has(t), "not when its dragon was killed")
	assert_true(_map.to_spawn(near, {}, 0).is_empty(), "not when there is no room")
	var both: Array[Vector3] = [far[0], near[0]]
	assert_eq(_map.to_spawn(both, {}, 6).count(t), 1, "once for two viewers")
	assert_true(_map.to_spawn([] as Array[Vector3], {}, 6).is_empty(), "nobody about: nothing")


func test_new_cells_are_worked_out_a_few_at_a_time() -> void:
	var map := _new_map(_shape)
	var t := _all[0]
	var near: Array[Vector3] = [t.lair]
	var known := func() -> int:
		var n := 0
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				if map.is_known(t.cell + Vector2i(dx, dz)):
					n += 1
		return n
	map.to_spawn(near, {}, 6, Callable(), 2)
	assert_eq(known.call(), 2, "two cells a call")
	var found := false
	for i in 5:
		for got in map.to_spawn(near, {}, 6, Callable(), 2):
			found = found or got.cell == t.cell
	assert_eq(known.call(), 9)
	assert_true(found, "found once its cell has been looked at")


func test_out_of_sight() -> void:
	var t := _all[0]
	var inside: Array[Vector3] = [t.lair + Vector3(0.0, 0.0, Territories.DESPAWN_RADIUS - 5.0)]
	var outside: Array[Vector3] = [t.lair + Vector3(0.0, 0.0, Territories.DESPAWN_RADIUS + 5.0)]
	assert_false(Territories.is_out_of_sight(t, inside))
	assert_true(Territories.is_out_of_sight(t, outside))
	assert_true(Territories.is_out_of_sight(t, [] as Array[Vector3]), "nobody about")
	assert_false(Territories.is_out_of_sight(t, [outside[0], inside[0]] as Array[Vector3]))


func test_water_along_finds_the_shallows_past_the_shore() -> void:
	var found := 0
	var dry := 0
	for t: Territory in _all.slice(0, 30):
		var best := Vector3.INF
		for i in 16:
			var within := 600.0 if best == Vector3.INF else Territories.flat(best, t.lair)
			var at := Territories.water_along(_shape, t.lair, TAU * i / 16.0, within)
			if at == Vector3.INF:
				continue
			assert_lt(Territories.flat(at, t.lair), within + Territories.WATER_WADE + 0.01, "nearer than the one before")
			best = at
		if best == Vector3.INF:
			dry += 1
			continue
		found += 1
		var depth := _shape.water_depth_at(best.x, best.z)
		assert_gt(depth, 0.0, "the drinking place is in water (%.2f m deep)" % depth)
		assert_eq(best.y, TerrainShape.SEA_LEVEL)
		var back := best + (t.lair - best).normalized() * (Territories.WATER_WADE + 3.0)
		assert_lt(_shape.water_depth_at(back.x, back.z), Territories.WATER_DEPTH + 0.5, "just past the shore")
	gut.p("%d of 30 lairs have water within 600 m, %d have none" % [found, dry])
	assert_gt(found, 5)


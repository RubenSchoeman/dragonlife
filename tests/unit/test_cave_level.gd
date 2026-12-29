extends GutTest
## The cave test level: its layout from the level number, its shape, and
## parity between the voxel graph and CaveLevelShape.

const LEVELS := 20
const SIZE := 8


func test_seeds_and_levels() -> void:
	assert_eq(CaveLevelShape.seed_of(1), -1001)
	assert_eq(CaveLevelShape.level_of(CaveLevelShape.seed_of(7)), 7)
	assert_true(CaveLevelShape.is_cave_seed(-1001))
	assert_false(CaveLevelShape.is_cave_seed(TestLevelShape.SEED))
	assert_false(CaveLevelShape.is_cave_seed(1))


func test_command_line() -> void:
	var c := NetConfig.from_args({"cavelevel": "3"})
	assert_eq(c.world_seed, CaveLevelShape.seed_of(3))
	assert_eq(c.save_name, "", "not saved unless --save is given")
	assert_eq(NetConfig.from_args({"cavelevel": "true"}).world_seed, CaveLevelShape.seed_of(1))
	assert_ne(NetConfig.from_args({"cavelevel": "x"}).error, "")
	assert_false(NetConfig.wants_menu({"cavelevel": "true"}))


func test_same_level_same_caves_and_others_differ() -> void:
	var a := CaveLevelLayout.new(4)
	var b := CaveLevelLayout.new(4)
	var c := CaveLevelLayout.new(5)
	assert_eq(str(a.rooms), str(b.rooms))
	assert_eq(str(a.tunnels), str(b.tunnels))
	assert_ne(str(a.rooms), str(c.rooms))


func test_every_level_has_every_width_and_all_rooms() -> void:
	var pits := 0
	for level in range(1, LEVELS + 1):
		var l := CaveLevelLayout.new(level)
		var rooms := l.rooms.filter(func(r: Dictionary) -> bool: return r["kind"] == &"cavern" or r["kind"] == &"chamber")
		assert_eq(rooms.size(), CaveLevelLayout.ROOMS, "level %d has all its rooms" % level)
		assert_eq(l.rooms.filter(func(r: Dictionary) -> bool: return r["kind"] == &"den").size(), CaveLevelLayout.DENS,
				"level %d has its dens" % level)
		for kind: StringName in CaveLevelLayout.TUNNEL_RADIUS:
			assert_gt(l.tunnels_of(kind).size(), 0, "level %d has a %s tunnel" % [level, kind])
		assert_false(l.find("shaft").is_empty(), "level %d has a way out" % level)
		if not l.find("pit").is_empty():
			pits += 1
	assert_gt(pits, LEVELS * 3 / 4, "most levels have a pit (%d of %d)" % [pits, LEVELS])


func test_an_adult_walks_to_every_room_but_the_dens() -> void:
	for level in range(1, LEVELS + 1):
		var l := CaveLevelLayout.new(level)
		var seen := {"hub": true}
		var todo: Array[String] = ["hub"]
		while not todo.is_empty():
			var at: String = todo.pop_back()
			for t: Dictionary in l.tunnels:
				if t["kind"] == &"crawl" or t["to"] == "surface":
					continue
				for pair: Array in [[t["from"], t["to"]], [t["to"], t["from"]]]:
					if pair[0] == at and not seen.has(pair[1]):
						seen[pair[1]] = true
						todo.append(pair[1])
		for r: Dictionary in l.rooms:
			if r["kind"] == &"den":
				assert_false(seen.has(r["name"]), "level %d: %s only by crawling" % [level, r["name"]])
			else:
				assert_true(seen.has(r["name"]), "level %d: an adult reaches %s" % [level, r["name"]])


func test_floors_and_slopes() -> void:
	for level in range(1, LEVELS + 1):
		var l := CaveLevelLayout.new(level)
		for r: Dictionary in l.rooms:
			var low := CaveLevelLayout.PIT_FLOOR_MIN if r["kind"] == &"pit" else CaveLevelLayout.FLOOR_MIN
			assert_between(float(r["floor"]), low - 0.01, CaveLevelLayout.FLOOR_MAX + 0.01)
			var top := (r["centre"] as Vector3).y + (r["radii"] as Vector3).y * (1.0 + CaveLevelLayout.WOBBLE)
			assert_lt(top, CaveLevelShape.SURFACE - 12.0, "level %d: %s stays under the surface" % [level, r["name"]])
		for t: Dictionary in l.tunnels:
			if not t["flat"]:
				continue
			var a: Vector3 = t["a"]
			var b: Vector3 = t["b"]
			var run := Vector2(a.x - b.x, a.z - b.z).length()
			assert_lt(absf(a.y - b.y), run * 0.6, "level %d: %s is not too steep" % [level, t["name"]])


func test_tunnels_are_as_high_as_their_class() -> void:
	for level in [1, 2, 3]:
		var shape := CaveLevelShape.new(CaveLevelShape.seed_of(level))
		for t: Dictionary in shape.layout.tunnels:
			if not t["flat"]:
				continue
			var r := float(t["radius"])
			var mid := shape.place_of(t["name"])
			var clear := CaveFinder.clear_above(shape, mid + Vector3(0.0, 0.3, 0.0))
			assert_gt(clear, 1.6 * r * (1.0 - CaveLevelLayout.WOBBLE) - 0.6,
					"level %d: %s (%s) is %.1f m high" % [level, t["name"], t["kind"], clear])


func test_spawn_in_the_hub() -> void:
	var shape := CaveLevelShape.new(CaveLevelShape.seed_of(1))
	var at := shape.find_land(Vector2.ZERO)
	var y := shape.spawn_height(at.x, at.y)
	assert_almost_eq(y, CaveLevelLayout.HUB_FLOOR, 2.0, "spawns on the hub's floor")
	assert_gt(shape.sdf_at(at.x, y + 1.0, at.y), 0.0, "in air")
	assert_lt(shape.sdf_at(at.x, y - 1.0, at.y), 0.0, "over rock")
	assert_lt(shape.sdf_at(300.0, 40.0, 300.0), 0.0, "solid rock away from the caves")
	assert_gt(shape.sdf_at(300.0, CaveLevelShape.SURFACE + 1.0, 300.0), 0.0, "open air over the surface")
	assert_almost_eq(shape.height_at(300.0, 300.0), CaveLevelShape.SURFACE, 0.01)


func test_shaft_reaches_the_surface() -> void:
	var shape := CaveLevelShape.new(CaveLevelShape.seed_of(2))
	var t := shape.layout.find("shaft")
	var top: Vector3 = t["b"]
	for y in range(int((t["a"] as Vector3).y), int(CaveLevelShape.SURFACE) + 2, 2):
		assert_gt(shape.sdf_at(top.x, float(y), top.z), 0.0, "air up the shaft at %d m" % y)


func test_graph_matches_shape() -> void:
	for level in [1, 6]:
		var shape := CaveLevelShape.new(CaveLevelShape.seed_of(level))
		var generator := TerrainGraphBuilder.build(shape)
		assert_not_null(generator)
		if generator == null:
			return
		var rng := RandomNumberGenerator.new()
		rng.seed = 7 + level
		var compared := 0
		var worst := 0.0
		var items := shape.layout.rooms + shape.layout.tunnels
		for block in 100:
			# Blocks round a room's or tunnel's wall.
			var item: Dictionary = items[rng.randi_range(0, items.size() - 1)]
			var c: Vector3 = item["centre"] if item.has("centre") else item["a"]
			var reach: float = (item["radii"] as Vector3).x if item.has("radii") else float(item["radius"])
			var dir := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
			var origin := Vector3i((c + dir * reach).floor()) - Vector3i.ONE * (SIZE / 2)
			var buffer := VoxelBuffer.new()
			buffer.create(SIZE, SIZE, SIZE)
			buffer.set_channel_depth(VoxelBuffer.CHANNEL_SDF, VoxelBuffer.DEPTH_32_BIT)
			generator.generate_block(buffer, origin, 0)
			for i in 24:
				var p := Vector3i(rng.randi_range(0, SIZE - 1), rng.randi_range(0, SIZE - 1), rng.randi_range(0, SIZE - 1))
				var got := buffer.get_voxel_f(p.x, p.y, p.z, VoxelBuffer.CHANNEL_SDF)
				var w := origin + p
				var want := shape.sdf_at(w.x, w.y, w.z)
				# Blocks the engine's range analysis proves are all air or all
				# rock come back filled with a constant; only compare real values.
				if absf(want) < 4.0 and absf(got) < 99.0:
					compared += 1
					worst = maxf(worst, absf(got - want))
		gut.p("level %d: compared %d voxels, worst difference %.4f" % [level, compared, worst])
		assert_gt(compared, 300)
		assert_lt(worst, 0.05, "level %d: graph and CaveLevelShape agree" % level)

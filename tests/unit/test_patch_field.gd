extends GutTest
## Ground patches (Phase 31 part b): PatchField (lay, feed, clear, expiry,
## the limit, queries, records), PatchIce.pick, the fire block, the
## content.


func _def(id := &"mud", radius := 3.0, seconds := 20.0, slow := 0.5) -> PatchDef:
	var d := PatchDef.new()
	d.id = id
	d.radius = radius
	d.seconds = seconds
	d.slow = slow
	d.height = 1.0
	return d


func test_lay_and_query() -> void:
	var f := PatchField.new()
	var mud := _def()
	var s := f.lay(mud, Vector3(10, 5, 10), 0.0)
	assert_eq(f.patches.size(), 1)
	assert_eq(f.at(Vector3(11, 5.5, 10)).size(), 1, "inside")
	assert_eq(f.at(Vector3(14, 5.5, 10)).size(), 0, "outside its radius")
	assert_eq(f.at(Vector3(14, 5.5, 10), 1.5).size(), 1, "a wide body reaches in")
	assert_eq(f.at(Vector3(10, 8.0, 10)).size(), 0, "above its height (flying over)")
	assert_eq(f.at(Vector3(10, 3.0, 10)).size(), 0, "well under its foot")
	assert_almost_eq(f.slow_at(Vector3(10, 5.5, 10)), 0.5, 0.001)
	assert_almost_eq(f.slow_at(Vector3(30, 5.5, 10)), 1.0, 0.001)
	assert_eq(s.ends, 20.0)


func test_feeding_and_trails() -> void:
	var f := PatchField.new()
	var mud := _def()
	var a := f.lay(mud, Vector3.ZERO, 0.0)
	var b := f.lay(mud, Vector3(1.0, 0, 0), 5.0)
	assert_eq(a, b, "near the same kind: fed")
	assert_eq(a.ends, 25.0, "fed: lasts longer")
	var c := f.lay(mud, Vector3(2.0, 0, 0), 6.0)
	assert_ne(a, c, "past half its radius: a new one (a trail)")
	var other := _def(&"frost", 3.0, 20.0, 0.7)
	assert_ne(f.lay(other, Vector3.ZERO, 6.0), a, "another kind never feeds it")
	assert_eq(f.at(Vector3(0, 0.5, 0)).size(), 3)
	assert_almost_eq(f.slow_at(Vector3(0, 0.5, 0)), 0.5, 0.001, "the strongest slow")


func test_patches_on_a_cell_border() -> void:
	var f := PatchField.new()
	f.lay(_def(), Vector3(7.5, 0, 7.5), 0.0)
	assert_eq(f.at(Vector3(9.5, 0.5, 9.5)).size(), 1, "filed in the neighbour cells too")
	assert_eq(f.at(Vector3(-0.5, 0.5, 7.5), 1.0).size(), 0)


func test_expiry() -> void:
	var f := PatchField.new()
	f.lay(_def(&"a", 3.0, 10.0), Vector3.ZERO, 0.0)
	f.lay(_def(&"b", 3.0, 30.0), Vector3(50, 0, 0), 0.0)
	f.step(9.0)
	assert_eq(f.patches.size(), 2)
	f.step(10.0)
	assert_eq(f.patches.size(), 1)
	assert_eq(f.at(Vector3(0, 0.5, 0)).size(), 0, "unhashed")
	f.step(31.0)
	assert_true(f.patches.is_empty())


func test_limit_drops_the_oldest() -> void:
	var f := PatchField.new()
	f.max_patches = 3
	var mud := _def()
	var first := f.lay(mud, Vector3(0, 0, 0), 0.0)
	for i in range(1, 4):
		f.lay(mud, Vector3(i * 20.0, 0, 0), float(i))
	assert_eq(f.patches.size(), 3)
	assert_false(f.patches.has(first.id), "the oldest went")
	assert_eq(int(f.stats.get("dropped", 0)), 1)


func test_clears() -> void:
	var f := PatchField.new()
	var ice := _def(&"ice")
	ice.walkable = true
	var lava := _def(&"lava")
	lava.clears = [&"ice"] as Array[StringName]
	f.lay(ice, Vector3(0, 0, 0), 0.0, true)
	f.lay(ice, Vector3(40, 0, 0), 0.0, true)
	f.lay(lava, Vector3(2, 0, 0), 1.0)
	assert_eq(f.patches.size(), 2, "the near ice melted, the far one stays")
	assert_null(f.ice_at(Vector3(0, 0, 0)))
	assert_not_null(f.ice_at(Vector3(40, 0, 0)))


func test_ice_holds_feet() -> void:
	var f := PatchField.new()
	var ice := _def(&"ice", 3.0)
	ice.walkable = true
	f.lay(ice, Vector3(0, 0, 0), 0.0, true)
	assert_not_null(f.ice_at(Vector3(1, 0.0, 1)), "standing on it")
	assert_not_null(f.ice_at(Vector3(1, -1.0, 1)), "sunk a little")
	assert_null(f.ice_at(Vector3(1, -3.0, 1)), "swimming deep under it")
	assert_null(f.ice_at(Vector3(4, 0.0, 0)), "beside it")
	assert_null(f.ice_at(Vector3(0, 5.0, 0)), "flying over it")
	assert_null(PatchField.new().ice_at(Vector3.ZERO))
	f.lay(_def(), Vector3(20, 0, 0), 0.0)
	assert_null(f.ice_at(Vector3(20, 0, 0)), "mud is no floor")


func test_blocks_fire() -> void:
	var f := PatchField.new()
	var wet := _def(&"wet")
	wet.blocks_fire = true
	f.lay(wet, Vector3.ZERO, 0.0)
	f.lay(_def(), Vector3(30, 0, 0), 0.0)
	assert_true(f.blocks_fire(Vector3(1, 0, 0)))
	assert_false(f.blocks_fire(Vector3(30, 0, 0)), "mud does not")
	assert_false(f.blocks_fire(Vector3(60, 0, 0)))
	var fires := FireField.new()
	fires.blocked = f.blocks_fire
	var blaze := fires.new_blaze()
	assert_null(fires.light_ground(Vector3(1, 0, 0), 0.0, blaze), "no fire on wet ground")
	assert_not_null(fires.light_ground(Vector3(60, 0, 0), 0.0, blaze))
	var tree := FloraDef.new()
	tree.id = &"t"
	tree.flammability = 1.0
	assert_null(fires.light_plant({"key": "k", "def": tree, "position": Vector3(0.5, 0, 0), "scale": 1.0}, 0.0, blaze),
			"a wet plant does not catch")


func test_remove_near_and_clear() -> void:
	var f := PatchField.new()
	f.lay(_def(&"a"), Vector3.ZERO, 0.0)
	f.lay(_def(&"b"), Vector3(1, 0, 0), 0.0)
	f.lay(_def(&"a"), Vector3(50, 0, 0), 0.0)
	assert_eq(f.remove_near(Vector3.ZERO, 2.0, [&"a"] as Array[StringName]), 1)
	assert_eq(f.patches.size(), 2)
	f.clear()
	assert_true(f.patches.is_empty())
	assert_eq(f.at(Vector3(1, 0.5, 0)).size(), 0)


func test_records_round_trip() -> void:
	var server := PatchField.new()
	var frost := PatchDef.load_by_id(&"frost")
	var ice := PatchDef.load_by_id(&"ice")
	assert_not_null(frost)
	assert_not_null(ice)
	server.lay(frost, Vector3(5, 2, 5), 100.0)
	server.lay(ice, Vector3(500, 0, 5), 100.0, true)
	server.lay(frost, Vector3(5000, 0, 0), 100.0)
	var recs := server.records(110.0, Vector3.ZERO, 800.0)
	assert_eq(recs.size(), 2, "only those in range")
	var client := PatchField.new()
	client.set_records(recs, 40.0)
	assert_eq(client.patches.size(), 2)
	assert_almost_eq(client.slow_at(Vector3(5, 2.5, 5)), frost.slow, 0.001, "the client slows the same")
	assert_not_null(client.ice_at(Vector3(500, 0, 5)), "and walks on the same ice")
	var s: PatchSpot = client.ice_at(Vector3(500, 0, 5))
	assert_true(s.on_water)
	assert_almost_eq(s.ends, 40.0 + (100.0 + ice.seconds - 110.0), 0.02, "its clock")
	client.step(40.0 + frost.seconds)
	assert_eq(client.patches.size(), 1, "the frost ends on the client too")
	var v := client.version
	client.set_records([], 50.0)
	assert_true(client.patches.is_empty())
	assert_gt(client.version, v)
	assert_null(PatchSpot.from_record([1, "nope", Vector3.ZERO, false, 1.0, 0.0], 0.0), "unknown kind")


func test_ice_pick() -> void:
	var f := PatchField.new()
	var ice := _def(&"ice")
	ice.walkable = true
	for i in PatchIce.POOL + 10:
		f.lay(ice, Vector3(i * 1.5 * ice.radius, 0, 0), 0.0, true)
	f.lay(_def(), Vector3(1, 0, 1), 0.0)
	var picks := PatchIce.pick(f, PackedVector3Array([Vector3.ZERO]))
	assert_eq(picks.size(), mini(PatchIce.POOL, floori(PatchIce.RANGE / (1.5 * ice.radius)) + 1))
	assert_eq(picks[0].position, Vector3.ZERO, "nearest first")
	for s in picks:
		assert_true(s.def.walkable)
	assert_true(PatchIce.pick(f, PackedVector3Array()).is_empty(), "no bodies: no colliders")


func test_slow_effect() -> void:
	var fx := StatusEffects.new()
	fx.slow(0.6, 0.4)
	assert_almost_eq(fx.speed_factor(), 0.6, 0.001)
	fx.slow(0.8, 1.0)
	assert_almost_eq(fx.speed_factor(), 0.6, 0.001, "the stronger stays")
	fx.step(1.1)
	assert_almost_eq(fx.speed_factor(), 1.0, 0.001)


func test_content() -> void:
	var ice := PatchDef.load_by_id(&"ice")
	assert_true(ice.walkable)
	assert_true(ice.problems().is_empty())
	for def: PatchDef in ContentRegistry.all("patches"):
		assert_true(def.problems().is_empty(), "%s: %s" % [def.id, def.problems()])
	var bad := _def()
	bad.look = &"nope"
	bad.radius = 50.0
	assert_eq(bad.problems().size(), 2)


func test_hides() -> void:
	var f := PatchField.new()
	var steam := _def(&"steam", 4.0)
	steam.height = 5.0
	steam.hides = true
	f.lay(steam, Vector3(0, 2, 0), 0.0)
	f.lay(_def(), Vector3(20, 2, 0), 0.0)
	assert_true(f.hides_at(Vector3(1, 4, 0)), "in the cloud")
	assert_true(f.hides_at(Vector3(0, 6.5, 0)), "a tall cloud hides high up")
	assert_false(f.hides_at(Vector3(0, 9, 0)), "over it")
	assert_false(f.hides_at(Vector3(20, 3, 0)), "mud does not hide")


func test_hybrid_patches() -> void:
	# Phase 31 task b3: each hybrid's ability leaves its patch.
	var want := {&"steam_breath": [&"steam", &"steam"], &"magma_spit": [&"lava", &"steam"],
			&"hail_breath": [&"frost", &"ice"], &"mud_spit": [&"mud", &""], &"crystal_shot": [&"crystal", &"ice"]}
	for id: StringName in want:
		var ab := ContentRegistry.get_def("abilities", id) as AbilityDef
		assert_eq([ab.patch, ab.water_patch], want[id], String(id))
	assert_gt((ContentRegistry.get_def("abilities", &"lightning_bolt") as AbilityDef).strikes, 0.0, "lightning strikes")
	var lava := PatchDef.load_by_id(&"lava")
	assert_true(lava.burns and lava.lights > 0.0 and lava.glow > 0.0)
	assert_true(lava.clears.has(&"ice"), "lava melts ice")
	assert_true(PatchDef.load_by_id(&"steam").hides)
	assert_true(PatchDef.load_by_id(&"mud").blocks_fire)
	assert_eq(PatchDef.load_by_id(&"crystal").look, &"shards")
	# Lava laid on ice melts it.
	var f := PatchField.new()
	var ice := PatchDef.load_by_id(&"ice")
	f.lay(ice, Vector3(0, 0, 0), 0.0, true)
	f.lay(lava, Vector3(1, 0, 0), 1.0)
	assert_eq(f.patches.size(), 1)
	assert_eq((f.patches.values()[0] as PatchSpot).def, lava)

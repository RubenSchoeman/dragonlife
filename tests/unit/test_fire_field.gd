extends GutTest
## Wildfire: FireRules and FireField (lighting, spreading, the blaze limit,
## going out, burnt plants growing back, douse, the touch lookup), grass
## fire, rain and charred ground.


func _def(flam := 1.0, climbable := true, burn := 40.0) -> FloraDef:
	var d := FloraDef.new()
	d.id = &"test_tree"
	d.flammability = flam
	d.climbable = climbable
	d.trunk_height = 5.0
	d.burn_seconds = burn
	return d


func _plant(key: String, at: Vector3, def: FloraDef, scale := 1.0) -> Dictionary:
	return {"key": key, "def": def, "position": at, "scale": scale}


## A row of trees `gap` m apart along x, as a plant finder.
func _row(field: FireField, count: int, gap: float, def: FloraDef) -> Array[Dictionary]:
	var plants: Array[Dictionary] = []
	for i in count:
		plants.append(_plant("t%d" % i, Vector3(i * gap, 0.0, 0.0), def))
	field.find_plants = func(p: Vector3, r: float) -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		for pl in plants:
			if (pl["position"] as Vector3).distance_to(p) <= r and not field.burnt.has(pl["key"]):
				out.append(pl)
		return out
	return plants


func _run(field: FireField, from: float, seconds: float, dt := 0.25) -> float:
	var t := from
	while t < from + seconds:
		t += dt
		field.step(t, dt)
	return t


func test_light_chance_falls_off_with_distance() -> void:
	var near := FireRules.light_chance(0.12, 1.0, 0.0, 6.0, 1.0, 1.0)
	var mid := FireRules.light_chance(0.12, 1.0, 3.0, 6.0, 1.0, 1.0)
	assert_almost_eq(near, 0.12, 0.0001)
	assert_almost_eq(mid, 0.06, 0.0001)
	assert_eq(FireRules.light_chance(0.12, 1.0, 6.0, 6.0, 1.0, 1.0), 0.0, "none at its reach")
	assert_eq(FireRules.light_chance(0.12, 0.0, 0.0, 6.0, 1.0, 1.0), 0.0, "rocks never catch")
	assert_eq(FireRules.light_chance(0.12, 1.0, 0.0, 6.0, 1.0, 0.0), 0.0, "spread 0: never")


func test_touches_ground_and_tree() -> void:
	var g := FireSpot.new()
	g.position = Vector3(10, 5, 10)
	assert_true(FireRules.touches(g, Vector3(11, 5.5, 10), 0.3))
	assert_false(FireRules.touches(g, Vector3(14, 5.5, 10), 0.3), "too far to the side")
	assert_false(FireRules.touches(g, Vector3(10, 12, 10), 0.5), "flying over it")
	var t := FireSpot.new()
	t.kind = FireSpot.PLANT
	t.position = Vector3.ZERO
	t.radius = 2.0
	t.height = 15.0
	assert_true(FireRules.touches(t, Vector3(1, 12, 0), 1.0), "perched in a burning crown")


func test_fresh_ground_is_not_hot_yet() -> void:
	var f := FireField.new()
	var s := f.light_ground(Vector3.ZERO, 10.0, f.new_blaze())
	assert_null(f.touching(Vector3(0, 0.5, 0), 0.5, 10.5), "still catching")
	assert_eq(f.touching(Vector3(0, 0.5, 0), 0.5, 11.2), s)


func test_breath_feeds_ground_fire_nearby() -> void:
	var f := FireField.new()
	var b := f.blaze_for(7)
	var s := f.light_ground(Vector3.ZERO, 0.0, b)
	var again := f.light_ground(Vector3(1, 0, 0), 5.0, f.blaze_for(7))
	assert_eq(again, s, "merged")
	assert_eq(f.fires.size(), 1)
	assert_almost_eq(s.ends, 5.0 + FireRules.GROUND_SECONDS, 0.001, "burns longer")
	assert_ne(f.light_ground(Vector3(10, 0, 0), 5.0, b), s, "far enough away: another")


func test_ground_goes_out() -> void:
	var f := FireField.new()
	f.light_ground(Vector3.ZERO, 0.0, f.new_blaze())
	_run(f, 0.0, FireRules.GROUND_SECONDS + 0.5)
	assert_eq(f.fires.size(), 0)
	assert_eq(f.blazes.size(), 0, "a blaze with nothing burning is gone")
	assert_null(f.touching(Vector3(0, 0.5, 0), 0.5, 30.0))


func test_rocks_do_not_catch() -> void:
	var f := FireField.new()
	assert_null(f.light_plant(_plant("r", Vector3.ZERO, _def(0.0)), 0.0, f.new_blaze()))


func test_tree_burns_down_and_grows_back() -> void:
	var f := FireField.new()
	var def := _def(1.0, true, 40.0)
	var s := f.light_plant(_plant("a", Vector3.ZERO, def, 2.0), 0.0, f.new_blaze())
	assert_not_null(s)
	assert_true(f.is_burning("a"))
	assert_null(f.light_plant(_plant("a", Vector3.ZERO, def, 2.0), 1.0, f.new_blaze()), "burning already")
	assert_almost_eq(s.height, (5.0 + 1.0) * 2.0, 0.001)
	var t := _run(f, 0.0, 41.0)
	assert_false(f.is_burning("a"))
	assert_true(f.burnt.has("a"), "burnt down")
	assert_null(f.light_plant(_plant("a", Vector3.ZERO, def, 2.0), t, f.new_blaze()), "nothing left to burn")
	_run(f, t, FireRules.BURNT_DAYS * f.day_length - 2.0, 1.0)
	assert_true(f.burnt.has("a"), "still gone just before %d in-game days" % FireRules.BURNT_DAYS)
	_run(f, t + FireRules.BURNT_DAYS * f.day_length - 2.0, 3.0, 1.0)
	assert_false(f.burnt.has("a"), "grown back")


func test_fire_spreads_along_a_row() -> void:
	var f := FireField.new()
	f.rng.seed = 3
	var def := _def(1.0, true, 60.0)
	_row(f, 6, 3.0, def)
	f.light_plant(_plant("t0", Vector3.ZERO, def), 0.0, f.new_blaze())
	_run(f, 0.0, 200.0)
	assert_eq(f.burnt.size(), 6, "the whole row burnt (%s)" % str(f.stats))
	assert_eq(int(f.stats.get("spread", 0)), 5)


func test_no_spread_beyond_reach() -> void:
	var f := FireField.new()
	var def := _def(1.0, true, 60.0)
	_row(f, 3, FireRules.spread_reach(1.0) + 1.0, def)
	f.light_plant(_plant("t0", Vector3.ZERO, def), 0.0, f.new_blaze())
	_run(f, 0.0, 70.0)
	assert_eq(f.burnt.size(), 1, "the gap stops it")


func test_blaze_limit() -> void:
	var f := FireField.new()
	f.rng.seed = 5
	f.max_blaze = 4
	var def := _def(1.0, true, 1000.0)
	_row(f, 12, 2.0, def)
	f.light_plant(_plant("t0", Vector3.ZERO, def), 0.0, f.new_blaze())
	_run(f, 0.0, 250.0)
	assert_eq(f.burning_plants(), 4, "no more than the blaze limit")
	f.max_blaze = 8
	_run(f, 250.0, 120.0)
	assert_eq(f.burning_plants(), 8, "raised: it grows on")


func test_limit_on_fires_at_once() -> void:
	var f := FireField.new()
	f.max_fires = 2
	var b := f.new_blaze()
	f.light_ground(Vector3.ZERO, 0.0, b)
	f.light_ground(Vector3(10, 0, 0), 0.0, b)
	assert_null(f.light_ground(Vector3(20, 0, 0), 0.0, b))
	assert_eq(int(f.stats.get("refused", 0)), 1)


func test_spread_zero_stops_spreading() -> void:
	var f := FireField.new()
	f.spread_ratio = 0.0
	var def := _def(1.0, true, 60.0)
	_row(f, 3, 2.0, def)
	f.light_plant(_plant("t0", Vector3.ZERO, def), 0.0, f.new_blaze())
	_run(f, 0.0, 50.0)
	assert_eq(f.burning_plants(), 1)


func test_douse_puts_out_without_burning() -> void:
	var f := FireField.new()
	var def := _def()
	f.light_plant(_plant("a", Vector3.ZERO, def), 0.0, f.new_blaze())
	f.light_ground(Vector3(3, 0, 0), 0.0, f.new_blaze())
	f.light_ground(Vector3(50, 0, 0), 0.0, f.new_blaze())
	assert_eq(f.douse(Vector3(1, 0, 0), 3.0), 2)
	assert_false(f.burnt.has("a"), "put out, not burnt")
	assert_eq(f.fires.size(), 1)


func test_one_blaze_per_starter_while_it_burns() -> void:
	var f := FireField.new()
	var b := f.blaze_for(9)
	f.light_ground(Vector3.ZERO, 0.0, b)
	assert_eq(f.blaze_for(9), b)
	assert_ne(f.blaze_for(10), b)
	_run(f, 0.0, FireRules.GROUND_SECONDS + 1.0)
	assert_ne(f.blaze_for(9), b, "burnt out: a new one")


func test_touching_uses_the_hash() -> void:
	var f := FireField.new()
	var s := f.light_plant(_plant("a", Vector3(100, 0, -40), _def(), 1.5), 0.0, f.new_blaze())
	assert_eq(f.touching(Vector3(101, 3, -40), 0.5, 1.0), s)
	assert_null(f.touching(Vector3(140, 3, -40), 0.5, 1.0))


func test_flames_layout() -> void:
	var g := FireSpot.new()
	assert_eq(FireRules.flames(g).size(), 4)
	var t := FireSpot.new()
	t.kind = FireSpot.PLANT
	t.scale = 2.0
	t.radius = 1.6
	t.height = 15.0
	var fl := FireRules.flames(t)
	assert_eq(fl.size(), 9, "a trunk flame and eight in the crown")
	assert_gt(fl[8].y, 12.0, "crown flames up top")
	assert_lt(fl[1].y, 6.0, "and lower down")


func test_record_round_trip() -> void:
	var s := FireSpot.new()
	s.id = 4
	s.kind = FireSpot.PLANT
	s.position = Vector3(1, 2, 3)
	s.started = 10.0
	s.ends = 50.0
	s.flora_id = &"oak"
	s.scale = 2.0
	var r := FireSpot.from_record(s.to_record(20.0))
	assert_eq(r.id, 4)
	assert_eq(r.flora_id, &"oak")
	assert_almost_eq(r.ends, 30.0, 0.01, "seconds left")
	assert_almost_eq(r.started, -10.0, 0.01, "seconds ago")


func test_ignite_keeps_the_hotter_burn() -> void:
	var fx := StatusEffects.new()
	fx.ignite(4.0, 3.0, -2, Vector3.ONE)
	fx.ignite(2.0, 1.0)
	assert_eq(fx.burn_dps, 4.0)
	assert_eq(fx.burn_left, 3.0)
	assert_eq(fx.hit_from, Vector3.ONE)


func test_content_flammability() -> void:
	var oak := ContentRegistry.get_def("flora", &"oak") as FloraDef
	var boulder := ContentRegistry.get_def("flora", &"boulder") as FloraDef
	assert_gt(oak.flammability, 0.0, "trees burn")
	assert_eq(boulder.flammability, 0.0, "rocks do not")
	assert_gt((ContentRegistry.get_def("dragons", &"fire") as DragonDef).fire_resist, 0.5, "fire dragons shrug off most wildfire")


func test_knock_fells_a_plant_until_it_grows_back() -> void:
	var f := FireField.new()
	var def := _def()
	var v := f.version
	f.game_now = 10.0
	assert_true(f.knock(_plant("a", Vector3(1, 2, 3), def, 1.5), 10.0), "knocked down")
	assert_gt(f.version, v, "a change clients draw")
	var rec: Array = f.burnt["a"]
	assert_eq(rec[0], Vector3(1, 2, 3))
	assert_eq(rec[3], 10.0 + FireRules.KNOCKED_DAYS * f.day_length, "gone %.1f in-game days" % FireRules.KNOCKED_DAYS)
	assert_true(rec[4], "marked knocked, not burnt")
	assert_false(f.knock(_plant("a", Vector3(1, 2, 3), def, 1.5), 11.0), "down already")
	assert_null(f.light_plant(_plant("a", Vector3(1, 2, 3), def, 1.5), 11.0, f.new_blaze()), "a fallen plant does not catch")
	assert_eq(int(f.stats.get("knocked", 0)), 1)
	_run(f, 10.0, FireRules.KNOCKED_DAYS * f.day_length + 1.0, 1.0)
	assert_false(f.burnt.has("a"), "grown back")


func test_knock_puts_out_a_burning_plant() -> void:
	var f := FireField.new()
	var def := _def()
	f.light_plant(_plant("a", Vector3.ZERO, def), 0.0, f.new_blaze())
	assert_true(f.is_burning("a"))
	assert_true(f.knock(_plant("a", Vector3.ZERO, def), 1.0))
	assert_false(f.is_burning("a"), "the fire on it is out")
	assert_true(f.fires.is_empty())
	assert_true(f.burnt["a"][4], "lying, not charred")


func test_burnt_plants_are_not_knocked() -> void:
	var f := FireField.new()
	f.light_plant(_plant("a", Vector3.ZERO, _def(1.0, true, 5.0)), 0.0, f.new_blaze())
	_run(f, 0.0, 6.0)
	assert_true(f.burnt.has("a"))
	assert_false(f.burnt["a"][4], "burnt, not knocked")
	assert_false(f.knock(_plant("a", Vector3.ZERO, _def()), 7.0), "nothing left to knock")


func test_content_base_world_effects() -> void:
	var jet := AbilityDef.load_by_id(&"water_jet")
	var frost := AbilityDef.load_by_id(&"frost_breath")
	var rock := AbilityDef.load_by_id(&"rock_spit")
	assert_eq(jet.patch, &"wet", "the water jet wets the ground")
	var wet := PatchDef.load_by_id(&"wet")
	assert_true(wet != null and wet.blocks_fire and wet.douses and wet.slow == 1.0, "wet ground will not burn and does not slow")
	assert_eq(frost.patch, &"frost", "frost breath frosts the land")
	assert_eq(frost.water_patch, &"ice", "and freezes water")
	assert_eq(rock.plant_effect, &"knock", "rock spit knocks plants down")


# --- Grass fire, rain, charred ground (owner request 2026-12-27) --------------

## A flat field: ground everywhere at y 0, grass `fuel` where x < `edge`.
func _meadow(f: FireField, fuel := 1.0, edge := INF) -> void:
	f.ground_at = func(x: float, z: float) -> Vector3: return Vector3(x, 0.0, z)
	f.grass_fuel = func(p: Vector3) -> float: return fuel if p.x < edge else 0.0


func test_grass_chance() -> void:
	assert_eq(FireRules.grass_chance(0.0, 0.0, 0.0, 1.0, 1.0), 0.0, "no grass, no spread")
	var full := FireRules.grass_chance(1.0, 0.0, 0.0, 1.0, 1.0)
	assert_almost_eq(full, FireRules.GRASS_SPREAD_PER_SECOND, 0.0001)
	assert_lt(FireRules.grass_chance(1.0, 0.5, 0.0, 1.0, 1.0), full, "rain slows it")
	assert_eq(FireRules.grass_chance(1.0, 1.0, 0.0, 1.0, 1.0), 0.0, "full rain stops it")
	assert_gt(FireRules.grass_chance(1.0, 0.0, 1.0, 1.0, 1.0), full, "faster with the wind")
	assert_lt(FireRules.grass_chance(1.0, 0.0, -1.0, 1.0, 1.0), full, "slower against it")


func test_scar_curves() -> void:
	assert_eq(FireRules.scar_char(0.0, 100.0), 1.0, "black when fresh")
	assert_eq(FireRules.scar_char(40.0, 100.0), 1.0, "still black before half its life")
	assert_eq(FireRules.scar_char(100.0, 100.0), 0.0, "gone at the end")
	assert_eq(FireRules.scar_bare(10.0, 100.0), 1.0, "no grass at first")
	assert_eq(FireRules.scar_bare(100.0, 100.0), 0.0, "grass back at the end")
	assert_lt(FireRules.scar_bare(60.0, 100.0), 1.0, "growing back by then")


func test_ground_fire_creeps_through_grass() -> void:
	var f := FireField.new()
	f.rng.seed = 5
	_meadow(f)
	var s := f.light_ground(Vector3.ZERO, 0.0, f.new_blaze())
	assert_almost_eq(s.fuel, 1.0, 0.001, "burning ground knows its grass")
	_run(f, 0.0, 30.0)
	assert_gt(int(f.stats.get("grass", 0)), 5, "the grass caught round it (%s)" % str(f.stats))
	var far := 0.0
	for sc: Array in f.scars.values():
		far = maxf(far, Vector2(sc[0], sc[1]).length())
	assert_gt(far, 6.0, "it crept away from where it started (%.1f m)" % far)


func test_grass_fire_stops_where_the_grass_ends() -> void:
	var f := FireField.new()
	f.rng.seed = 6
	_meadow(f)
	f.grass_fuel = func(p: Vector3) -> float: return 1.0 if absf(p.x) < 10.0 and absf(p.z) < 10.0 else 0.0
	f.light_ground(Vector3.ZERO, 0.0, f.new_blaze())
	_run(f, 0.0, 80.0)
	for sc: Array in f.scars.values():
		assert_lt(maxf(absf(sc[0]), absf(sc[1])), 10.0, "no grass fire past the edge")
	assert_true(f.fires.is_empty(), "it burnt out (%s)" % f.describe())


func test_grass_does_not_burn_twice() -> void:
	var f := FireField.new()
	_meadow(f)
	f.light_ground(Vector3.ZERO, 0.0, f.new_blaze())
	assert_true(f.is_scorched(Vector3(0.5, 0.0, 0.0)), "charred where it burns")
	assert_false(f.is_scorched(Vector3(6.0, 0.0, 0.0)), "not further out")
	var s := FireSpot.new()
	s.position = Vector3(3.0, 0.0, 0.0)
	s.blaze = f.new_blaze()
	assert_null(f._light_grass_at(s, Vector2(0.3, 0.0), 1.0), "burnt grass does not catch again")
	f.game_now = f.scar_life() * 0.97
	assert_false(f.is_scorched(Vector3(0.5, 0.0, 0.0)), "the grass has grown back by the end")


func test_grass_limit_per_blaze() -> void:
	var f := FireField.new()
	f.rng.seed = 7
	_meadow(f)
	f.max_grass = 4
	f.max_fires = 1000
	var b := f.new_blaze()
	f.light_ground(Vector3.ZERO, 0.0, b)
	_run(f, 0.0, 60.0)
	assert_eq(int(f.stats.get("grass", 0)), 4, "no more grass than the limit")


func test_burning_tree_lights_the_grass_under_it() -> void:
	var f := FireField.new()
	_meadow(f)
	f.light_plant(_plant("a", Vector3.ZERO, _def(1.0, true, 40.0)), 0.0, f.new_blaze())
	_run(f, 0.0, FireRules.PLANT_LIGHTS_GRASS + 1.5)
	assert_eq(int(f.stats.get("grass", 0)), 1, "the grass at its foot caught (%s)" % str(f.stats))


func test_grass_fire_lights_trees() -> void:
	var f := FireField.new()
	f.rng.seed = 8
	_meadow(f)
	var def := _def(1.0, true, 40.0)
	var plants := _row(f, 1, 1.0, def)
	plants[0]["position"] = Vector3(12.0, 0.0, 0.0)
	f.light_ground(Vector3.ZERO, 0.0, f.new_blaze())
	_run(f, 0.0, 90.0)
	assert_true(f.is_burning("t0") or f.burnt.has("t0"), "the grass fire reached the tree (%s)" % str(f.stats))


func test_rain_puts_fires_out() -> void:
	var f := FireField.new()
	f.rng.seed = 9
	f.rain_at = func(_p: Vector3) -> float: return 1.0
	var def := _def(1.0, true, 1000.0)
	f.light_plant(_plant("a", Vector3.ZERO, def), 0.0, f.new_blaze())
	_run(f, 0.0, 20.0)
	assert_true(f.fires.is_empty(), "the rain put it out")
	assert_eq(int(f.stats.get("rained_out", 0)), 1)
	assert_false(f.burnt.has("a"), "put out, not burnt down")


func test_no_rain_no_douse() -> void:
	var f := FireField.new()
	f.rain_at = func(_p: Vector3) -> float: return 0.0
	f.light_plant(_plant("a", Vector3.ZERO, _def(1.0, true, 1000.0)), 0.0, f.new_blaze())
	_run(f, 0.0, 20.0)
	assert_eq(f.fires.size(), 1)


func test_scars_merge_fade_and_clear() -> void:
	var f := FireField.new()
	f.add_scar(Vector3.ZERO, 2.0)
	f.add_scar(Vector3(0.5, 0.0, 0.0), 1.5)
	assert_eq(f.scars.size(), 1, "a smaller scar next to a bigger one only refreshes it")
	f.add_scar(Vector3(10.0, 0.0, 0.0), 2.0)
	assert_eq(f.scars.size(), 2)
	var rec := f.scar_records()
	assert_eq(rec.size(), 8, "four floats a scar")
	assert_eq(f.scar_records(Vector3(10.0, 0.0, 0.0), 3.0).size(), 4, "only the near ones")
	_run(f, 0.0, f.scar_life() + 2.0, 5.0)
	assert_true(f.scars.is_empty(), "faded away after %d in-game days" % FireRules.SCAR_DAYS)
	f.add_scar(Vector3.ZERO, 2.0)
	var v := f.scar_version
	f.clear()
	assert_true(f.scars.is_empty() and f.scar_version > v, "clear takes the char away")


func test_tree_burning_down_chars_its_foot() -> void:
	var f := FireField.new()
	f.light_plant(_plant("a", Vector3(5.0, 0.0, 5.0), _def(1.0, true, 10.0), 2.0), 0.0, f.new_blaze())
	_run(f, 0.0, 11.0)
	assert_true(f.burnt.has("a"))
	assert_true(f.is_scorched(Vector3(5.0, 0.0, 6.0)), "charred round the trunk")


func test_grass_point_density() -> void:
	var b := BiomeDef.new()
	assert_eq(GrassRules.point_density(b, null, 0.0, 0.0, 10.0), 0.0, "no grass in the biome")
	b.grass_density = 0.6
	assert_almost_eq(GrassRules.point_density(b, null, 0.0, 0.0, 10.0), 0.6, 0.001)
	assert_eq(GrassRules.point_density(b, null, 0.0, 0.0, TerrainShape.SEA_LEVEL), 0.0, "none at the water's edge")


func test_scorch_map_paints_and_ages() -> void:
	var m := ScorchMap.new()
	m.update(Vector3.ZERO, 0.0)
	m.set_scars(PackedFloat32Array([4.0, 4.0, 3.0, 50.0]), 100.0)
	var at := m.sample(4.0, 4.0)
	assert_almost_eq(at.x, 1.0, 0.001, "covered in the middle")
	assert_almost_eq(at.y, 50.0, 0.001, "with its burn time")
	assert_eq(m.sample(40.0, 40.0).x, 0.0, "nothing far off")
	m.set_scars(PackedFloat32Array([4.0, 4.0, 3.0, 80.0]), 100.0)
	assert_almost_eq(m.sample(4.0, 4.0).y, 80.0, 0.001, "burnt again: the newer time")
	var n := m.repaints
	m.update(Vector3(1000.0, 0.0, 0.0), 0.0)
	assert_eq(m.repaints, n + 1, "moved far: repainted round the camera")
	assert_eq(m.sample(4.0, 4.0).x, 0.0, "the old place is off the map now")


func test_burnt_land_saves_and_loads() -> void:
	var f := FireField.new()
	f.game_now = 100.0
	f.light_plant(_plant("a", Vector3(1, 2, 3), _def(1.0, true, 10.0), 1.5), 0.0, f.new_blaze())
	_run(f, 0.0, 11.0)
	f.game_now = 120.0
	f.knock(_plant("k", Vector3(9, 0, 9), _def()), 0.0)
	f.add_scar(Vector3(40.0, 0.0, 40.0), 2.0)
	var data := JSON.parse_string(JSON.stringify(f.to_save())) as Dictionary
	var g := FireField.new()
	var hidden := g.burnt
	g.from_save(data)
	assert_same(g.burnt, hidden, "the finders' hidden set is the same dictionary")
	assert_eq(g.burnt.keys().size(), 2)
	assert_eq(g.burnt["a"][0], Vector3(1, 2, 3))
	assert_eq(g.burnt["a"][3], f.burnt["a"][3], "grows back at the same game time")
	assert_true(g.burnt["k"][4], "still knocked, not burnt")
	assert_eq(g.scars.size(), f.scars.size())
	assert_true(g.is_scorched(Vector3(40.0, 0.0, 40.0)), "the charred ground is back")
	g.step(0.0, 0.25, f.burnt["a"][3] + 1.0)
	assert_false(g.burnt.has("a"), "and does grow back after loading")
	g.from_save({})
	assert_true(g.burnt.is_empty() and g.scars.is_empty(), "an empty save clears it")


func test_plants_standing_in_burning_grass_always_catch() -> void:
	for seed in 5:
		var f := FireField.new()
		f.rng.seed = seed
		var bush := _def(0.3, false, 10.0)  # barely flammable: by chance alone it would often survive
		var plants := _row(f, 1, 1.0, bush)
		plants[0]["position"] = Vector3(1.0, 0.0, 0.0)
		f.light_ground(Vector3.ZERO, 0.0, f.new_blaze())
		_run(f, 0.0, FireRules.CATCH_SECONDS + FireRules.SPREAD_EVERY + 0.5)
		assert_true(f.is_burning("t0"), "seed %d: a bush inside the flames caught" % seed)


func test_a_breath_lights_a_giant_at_its_foot_and_in_its_crown() -> void:
	# A redwood's middle is 20 m up: judged by it, no breath from the ground
	# could light one (owner request 2026-12-30: all trees can catch fire).
	var ab := AbilityDef.load_by_id(&"fire_breath")
	var tree := ContentRegistry.get_def("flora", &"redwood") as FloraDef
	var foot := Vector3(0.0, 10.0, 0.0)
	var scale := 6.0
	for y: float in [12.0, 30.0, 48.0]:
		var origin := Vector3(0.0, y, 8.0)
		var at := FireRules.breath_target(tree, scale, foot, origin, Vector3.FORWARD)
		assert_true(AbilityRules.in_cone(ab, origin, Vector3.FORWARD, at, 1.0), "level at %.0f m" % y)
		assert_false(AbilityRules.in_cone(ab, origin, Vector3.BACK, at, 1.0), "not behind it")
	var over := Vector3(0.0, 100.0, 8.0)
	var top := FireRules.breath_target(tree, scale, foot, over, Vector3.FORWARD)
	assert_almost_eq(top.y, foot.y + FireRules.plant_height(tree, scale), 0.01, "no higher than its top")
	assert_false(AbilityRules.in_cone(ab, over, Vector3.FORWARD, top, 1.0), "flying far over it")

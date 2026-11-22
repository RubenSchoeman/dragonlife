extends GutTest
## Phase 27 task 3: farm buildings, fences and the well with health.
## FarmStrike (claw, breath, splash, solid), FarmBuildingService (ratios,
## breaking, saves and the record), broken segments not solid, the
## registry's "every elemental attack hurts every building" rule. See
## docs/design/farms.md, "Phase 27".

const Registry := preload("res://src/core/content_registry.gd")


func _make_farm(seed: int = 77) -> FarmSite:
	var f := FarmSite.new()
	f.def = FarmDef.by_id(&"farm")
	f.castle_id = &"t"
	f.id = &"t/0"
	f.centre = Vector3(10, 1.5, -20)
	f.base = 1.5
	f.ground_low = 0.0
	f.ground_high = 1.3
	f.footprint = FarmSites.YARD
	f.yaw = 0.6
	f.layout_seed = seed
	return f


func _service(f: FarmSite) -> FarmBuildingService:
	var fb := FarmBuildingService.new(null)
	fb.extra.append(f)
	return fb


## A point `out` m off `seg`'s front face (local -z side) at half its
## height, and the way back to its middle (world).
func _before(f: FarmSite, seg: CastleSegment, out: float) -> Array:
	var b := seg.bounds
	var mid := Vector3(b.get_center().x, b.position.y + b.size.y * 0.5, b.get_center().z)
	var from := Vector3(mid.x, mid.y, b.position.z - out)
	var xf := f.transform()
	return [xf * from, ((xf * mid) - (xf * from)).normalized()]


func _breathe(fb: FarmBuildingService, ab: AbilityDef, at: Array, seconds: float) -> void:
	var dt := 0.1
	for i in int(roundf(seconds / dt)):
		fb.breath(ab, at[0], at[1], AbilityRules.breath_damage(ab, dt, 1.0))


func test_fire_burns_the_barn_in_about_ten_seconds() -> void:
	var f := _make_farm()
	var fb := _service(f)
	var barn := f.layout().barn
	var fire := AbilityDef.load_by_id(&"fire_breath")
	var at := _before(f, barn, 4.0)
	assert_true(FarmStrike.cone_segments(f, fire, at[0], at[1]).has(barn), "the cone reaches the barn")
	_breathe(fb, fire, at, 9.0)
	assert_false(f.broken.has(barn.index), "still standing after 9 s (%.0f left)" % fb.walls_of(f).health_of(barn))
	_breathe(fb, fire, at, 1.5)
	assert_true(f.broken.has(barn.index), "burnt down after 10.5 s")
	assert_eq(fb.walls_of(f).health_of(barn), 0.0)
	assert_gte(int(fb.stats["breaks"]), 1, "the barn and what else stood in the flames")


func test_frost_and_water_take_longer_but_get_there() -> void:
	var f := _make_farm()
	var fb := _service(f)
	var barn := f.layout().barn
	var frost := AbilityDef.load_by_id(&"frost_breath")
	var at := _before(f, barn, 4.0)
	_breathe(fb, frost, at, 30.0)
	assert_false(f.broken.has(barn.index), "frost: not yet after 30 s")
	_breathe(fb, frost, at, 15.0)
	assert_true(f.broken.has(barn.index), "frost: broken in about 42 s")
	# A water jet washes a fence piece away in about 10 s.
	var water := AbilityDef.load_by_id(&"water_jet")
	var fence := f.layout().of_kind(&"fence")[0]
	var f2 := _make_farm()
	var fb2 := _service(f2)
	var at2 := _before(f2, f2.layout().segments[fence.index], 3.0)
	_breathe(fb2, water, at2, 11.0)
	assert_true(f2.broken.has(fence.index), "the fence washed away")


func test_claws_shots_and_what_is_solid() -> void:
	var f := _make_farm()
	var fb := _service(f)
	var house := f.layout().house
	var centre := f.transform() * house.bounds.get_center()
	assert_true(FarmStrike.solid_at(f, centre), "the house is solid")
	var spit := AbilityDef.load_by_id(&"rock_spit")
	var on_roof := f.transform() * Vector3(house.bounds.get_center().x, house.top() + 0.1, house.bounds.get_center().z)
	assert_gt(fb.shot(spit, on_roof, spit.damage), 0, "a shot on the house hits it")
	assert_almost_eq(fb.walls_of(f).health_of(house), house.health - spit.damage * spit.wood_ratio, 0.01)
	assert_eq(fb.stops_shot(centre), f, "a shot flying into the house stops there")
	var arrow := AbilityDef.load_by_id(&"arrow")
	assert_eq(fb.shot(arrow, on_roof, arrow.damage), 0, "an arrow does nothing to timber")
	var boxes := FarmMeshes.collision_boxes(f).size()
	var hulls := FarmMeshes.collision_hulls(f).size()
	fb.break_now(f, house)
	assert_false(FarmStrike.solid_at(f, centre), "a broken house is not solid")
	assert_eq(FarmMeshes.collision_boxes(f).size(), boxes - house.boxes.size(), "its boxes gone")
	assert_eq(FarmMeshes.collision_hulls(f).size(), hulls - 1, "its roof gone")
	assert_not_null(FarmMeshes.build(f), "drawn as a heap")
	assert_eq(fb.shot(spit, on_roof, spit.damage), 0, "nothing left to hit there")
	# A claw at the barn's wall.
	var barn := f.layout().barn
	var def := DragonDef.load_by_id(&"fire")
	var at := _before(f, barn, def.claw_reach * 0.5)
	var yaw := atan2(-(at[1] as Vector3).x, -(at[1] as Vector3).z)
	var segs := FarmStrike.claw_segments(f, def, at[0], yaw, 0.0)
	assert_true(segs.has(barn), "a claw at the barn's wall reaches it (yaw %.2f)" % yaw)


func test_a_broken_gate_opens_its_pen() -> void:
	var f := _make_farm()
	var fb := _service(f)
	var pen := f.layout().pens[0]
	assert_false(FarmAnimalService.is_broken(f, pen))
	var gate: CastleSegment = null
	for i in pen.segments:
		if f.layout().segments[i].kind == &"pen_gate":
			gate = f.layout().segments[i]
	fb.hit(f, gate, gate.health * 0.5)
	assert_false(FarmAnimalService.is_broken(f, pen), "half hurt: still shut")
	fb.hit(f, gate, gate.health)
	assert_true(FarmAnimalService.is_broken(f, pen), "broken: open")


func test_saves_and_the_record() -> void:
	var f := _make_farm()
	var fb := _service(f)
	var l := f.layout()
	fb.break_now(f, l.barn)
	fb.hit(f, l.well, 20.0)
	var out := {"t/0": {"pens": {"cow": 2}}}
	fb.add_to_save(out)
	assert_eq(int(out["t/0"]["pens"]["cow"]), 2, "the pens' keys kept")
	assert_true((out["t/0"] as Dictionary).has("walls"))
	var g := _make_farm()
	var back := _service(g)
	back.from_save(JSON.parse_string(JSON.stringify(out)))
	assert_true(g.broken.has(l.barn.index), "the barn comes back broken")
	assert_almost_eq(back.walls_of(g).health_of(g.layout().well), l.well.health - 20.0, 0.01)
	var rec := EntitySync.farm_record(f.id, null, null, fb.walls_of(f))
	assert_true((rec[1] as Dictionary).has("walls"), "the record carries the walls")
	assert_eq(int(rec[2]), fb.walls_of(f).version)
	# A client takes it: the same broken segments, and whole again on a
	# record without them.
	var c := _make_farm()
	var client := _service(c)
	client.set_damage(c, CastleWalls.damage_from(rec[1]["walls"]))
	assert_eq(c.broken, f.broken)
	client.set_damage(c, {})
	assert_true(c.broken.is_empty())


func test_every_elemental_ability_hurts_every_building() -> void:
	for ab: AbilityDef in ContentRegistry.all("abilities"):
		if ab.shooter != &"human" and ab.does_damage():
			assert_gt(ab.stone_ratio, 0.0, "%s hurts stone" % ab.id)
			assert_gt(ab.wood_ratio, 0.0, "%s hurts wood" % ab.id)
	var r: Node = autofree(Registry.new())
	r.scan("res://tests/unit/content_fixture")
	assert_string_contains("\n".join(r.problems()), "ability damp_breath: hurts nothing built")

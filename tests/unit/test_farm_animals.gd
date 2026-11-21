extends GutTest
## Phase 25: farm animals in their pens. FarmHerds counts, FarmGround (the
## terrace, fences, ramp, a broken gate), PenBrain (graze in the pen, run
## to its far side, chickens scatter) and FarmAnimalService (spawn near a
## player, fold away, deaths and strays struck off, a broken pen goes wild).
## See docs/design/farms.md, "Phase 25".


## Flat ground at y = 0 with farms standing on it.
class FarmTerrain:
	extends CreatureTerrain
	var ground := FarmGround.new()

	func sample(x: float, z: float) -> Vector2:
		var f := ground.site_at(x, z)
		return Vector2(0.0 if f == null else ground.stand(f, x, z, 0.0), 0.0)


var _farm: FarmSite
var _terrain: FarmTerrain


func before_each() -> void:
	_farm = _make_farm(&"farm", Vector3(0, 1.5, 0), 0.4)
	_terrain = FarmTerrain.new()
	_terrain.ground.extra.append(_farm)


func _make_farm(style: StringName, centre: Vector3, yaw: float) -> FarmSite:
	var f := FarmSite.new()
	f.def = FarmDef.by_id(style)
	f.castle_id = &"t"
	f.id = &"t/0"
	f.centre = centre
	f.base = centre.y
	f.ground_low = 0.0
	f.ground_high = centre.y - 0.2
	f.footprint = FarmSites.YARD
	f.yaw = yaw
	f.layout_seed = 77
	return f


func _service() -> FarmAnimalService:
	var sim := FaunaSim.new(_terrain)
	var fa := FarmAnimalService.new(sim)
	fa.extra.append(_farm)
	sim.farms = fa.find
	return fa


func _world(local: Vector3) -> Vector3:
	return PenBrain.world_spot(_farm, local)


func test_herds_count_die_save_and_load() -> void:
	var h := FarmHerds.of(_farm)
	assert_eq(h.count(&"cow"), 3)
	assert_eq(h.count(&"chicken"), 10)
	assert_false(h.differs())
	h.died(&"cow")
	h.died(&"cow")
	assert_eq(h.count(&"cow"), 1)
	assert_true(h.differs())
	var again := FarmHerds.of(_farm)
	again.from_save({"pens": {"cow": 1, "pig": 99, "dodo": 3}})
	assert_eq(again.count(&"cow"), 1)
	assert_eq(again.count(&"pig"), 4, "capped at full")
	assert_false(again.full.has(&"dodo"), "a kind the style does not keep is dropped")
	assert_eq(JSON.stringify(h.to_save()), JSON.stringify(FarmHerds.of(_farm).to_save()).replace("\"cow\":3", "\"cow\":1"))


func test_ground_terrace_fence_ramp_and_broken_gate() -> void:
	var l := _farm.layout()
	var pen := l.pen_of(&"cow")
	var inside := _world(Vector3(pen.rect.get_center().x, 0, pen.rect.get_center().y))
	assert_almost_eq(_terrain.sample(inside.x, inside.z).x, _farm.base, 0.01, "in a pen: on the terrace top")
	var far := _farm.transform() * Vector3(60, 0, 60)
	assert_eq(_terrain.sample(far.x, far.z).x, 0.0, "off the farm: the ground")
	# The pen's gate is a step too tall to climb.
	var gate := _world(pen.gate)
	assert_gt(_terrain.sample(gate.x, gate.z).x, _farm.base + 1.0, "a fence stands up from the terrace")
	# The ramp runs from the terrace down to the ground in front of the gate.
	var half := _farm.footprint * 0.5
	var top := _farm.transform() * Vector3(0, 0, -half - 0.1)
	var foot := _farm.transform() * Vector3(0, 0, -half - _farm.ramp_size().x + 0.1)
	assert_almost_eq(_terrain.sample(top.x, top.z).x, _farm.base, 0.1)
	assert_lt(_terrain.sample(foot.x, foot.z).x, 0.2)
	# A broken gate is no step any more.
	for seg in pen.segments:
		if l.segments[seg].kind == &"pen_gate":
			_farm.set_broken(seg)
	assert_almost_eq(_terrain.sample(gate.x, gate.z).x, _farm.base, 0.01, "a broken gate is walked through")


func test_a_fence_stops_a_running_animal() -> void:
	var pen := _farm.layout().pen_of(&"cow")
	var c := Creature.new(1, FaunaDef.find(&"cow"), 1.0, _world(Vector3(pen.rect.get_center().x, 0, pen.rect.get_center().y)))
	var out := (_world(pen.gate) - c.position)
	out.y = 0.0
	c.yaw = atan2(-out.x, -out.z)
	c.want_dir = out.normalized()
	c.want_speed = c.def.run_speed
	for i in 60:
		CreatureMotion.step(c, _terrain, FaunaSim.NEAR_STEP)
	assert_true(pen.has(_farm.to_local(c.position), -0.3), "still in its pen (%s)" % _farm.to_local(c.position))
	assert_true(c.blocked)


func test_pen_animals_graze_in_their_pen_and_run_to_its_far_side() -> void:
	var fa := _service()
	fa.update([_farm.centre])
	var sim := fa.sim
	assert_eq(sim.creatures.size(), FarmHerds.of(_farm).total(), "every head spawned")
	var l := _farm.layout()
	var none: Array[Dictionary] = []
	var viewers: Array[Vector3] = [_farm.centre]
	for i in 100:
		sim.step(FaunaSim.NEAR_STEP, viewers, none, none)
	for c: Creature in sim.creatures.values():
		assert_true(l.pens[c.pen].has(_farm.to_local(c.position), -0.3), "%s stays in its pen" % c.describe())
		assert_almost_eq(c.position.y, _farm.base, 0.05)
	# A dragon lands by the cow pen's middle side: the cows run to its far side.
	var pen := l.pen_of(&"cow")
	var cx := pen.rect.get_center()
	var near_side := _world(Vector3(cx.x, 0, cx.y)).lerp(_world(pen.gate), 1.6)
	var dragons: Array[Dictionary] = [{"id": 5, "position": near_side, "length": 6.0}]
	for i in 60:
		sim.step(FaunaSim.NEAR_STEP, viewers, dragons, none)
	var spots := PenBrain.far_spots(_farm, pen, near_side)
	for c: Creature in sim.creatures.values():
		if c.def.id != &"cow":
			continue
		assert_eq(c.state, Creature.State.FLEE)
		assert_lt(PenBrain._flat(c.position, spots[0]), 1.5, "%s ran to the far spot" % c.describe())
		assert_true(pen.has(_farm.to_local(c.position), -0.3), "and is still in its pen")


func test_chickens_scatter_about_their_pen() -> void:
	var fa := _service()
	fa.update([_farm.centre])
	var sim := fa.sim
	var pen := _farm.layout().pen_of(&"chicken")
	var cx := pen.rect.get_center()
	var at := _world(Vector3(cx.x, 0, cx.y)).lerp(_world(pen.gate), 1.5)
	var dragons: Array[Dictionary] = [{"id": 5, "position": at, "length": 6.0}]
	var none: Array[Dictionary] = []
	var viewers: Array[Vector3] = [_farm.centre]
	var goals := {}
	for i in 80:
		sim.step(FaunaSim.NEAR_STEP, viewers, dragons, none)
		for c: Creature in sim.creatures.values():
			if c.def.id == &"chicken" and c.goal != Vector3.INF:
				goals[c.goal] = true
	assert_gt(goals.size(), 2, "chickens head for more than one far spot")
	for c: Creature in sim.creatures.values():
		if c.def.id == &"chicken":
			assert_true(pen.has(_farm.to_local(c.position), -0.3), "%s stays in the coop" % c.describe())


func test_service_folds_far_kills_and_strays() -> void:
	var fa := _service()
	var full := FarmHerds.of(_farm).total()
	fa.update([_farm.centre + Vector3(FarmAnimalService.ENTER + 50.0, 0, 0)])
	assert_eq(fa.live_count(), 0, "nothing spawns past ENTER")
	fa.update([_farm.centre + Vector3(400, 0, 0)])
	assert_eq(fa.live_count(), full)
	# A pig killed is struck off.
	var pig: Creature
	for c: Creature in fa.sim.creatures.values():
		if c.def.id == &"pig":
			pig = c
	assert_true(fa.sim.damage(pig.id, 1000.0))
	fa.sim.take_events()
	assert_true(fa.died(pig))
	assert_eq(fa.herds_of(_farm).count(&"pig"), 3)
	# A cow dropped outside its pen leaves the farm, wild.
	var cow: Creature
	for c: Creature in fa.sim.creatures.values():
		if c.def.id == &"cow":
			cow = c
	cow.state = Creature.State.HELD
	cow.position = _farm.centre + Vector3(80, 0, 0)
	fa.update([_farm.centre])
	assert_eq(cow.farm, &"t/0", "held: still the farm's")
	cow.state = Creature.State.IDLE
	fa.update([_farm.centre])
	assert_eq(cow.farm, &"", "dropped outside: wild")
	assert_eq(fa.herds_of(_farm).count(&"cow"), 2)
	assert_true(fa.sim.creatures.has(cow.id), "with no spawner it stays where it is")
	# Away past LEAVE: folded; back: the same counts.
	fa.update([_farm.centre + Vector3(FarmAnimalService.LEAVE + 50.0, 0, 0)])
	assert_eq(fa.live_count(), 0)
	fa.update([_farm.centre])
	assert_eq(fa.live_count(), full - 2, "the dead and the stray stay gone")


func test_a_broken_pen_goes_wild() -> void:
	var fa := _service()
	fa.update([_farm.centre])
	var l := _farm.layout()
	var index := l.pens.find(l.pen_of(&"pig"))
	var pen := l.pens[index]
	for seg in pen.segments:
		if l.segments[seg].kind == &"pen_gate":
			_farm.set_broken(seg)
	fa.update([_farm.centre])
	assert_eq(fa.herds_of(_farm).count(&"pig"), 0, "every pig is gone from the farm")
	var wild := 0
	for c: Creature in fa.sim.creatures.values():
		if c.def.id == &"pig":
			assert_eq(c.farm, &"")
			assert_gt(c.scared, 0.0, "and bolts")
			wild += 1
	assert_eq(wild, 4)
	assert_eq(fa.herds_of(_farm).count(&"cow"), 3, "other pens keep theirs")


func test_cap_holds_nearest_first() -> void:
	var fa := _service()
	var other := _make_farm(&"grain", Vector3(200, 1.5, 0), 0.0)
	other.id = &"t/1"
	fa.extra.append(other)
	_terrain.ground.extra.append(other)
	var old_cap := FarmAnimalService.CAP
	fa.update([Vector3(230, 0, 0)])
	assert_lte(fa.live_count(), old_cap)
	assert_eq(fa.live_of(&"t/1").size(), FarmHerds.of(other).total(), "the nearer farm is filled first")


func test_produce_grows_from_the_clock_and_is_taken() -> void:
	var cow := FaunaDef.find(&"cow")
	var pig := FaunaDef.find(&"pig")
	assert_true(ProduceRules.gives(cow))
	assert_false(ProduceRules.gives(pig), "pigs give nothing but meat")
	assert_eq(ProduceRules.stock_at([], 3, cow, 5.0), 3.0, "no record: full")
	# Milked dry at hour 10: one a head every 12 h, at most one a head.
	var out := ProduceRules.take([], 5, 3, cow, 10.0)
	assert_eq(int(out[1]), 3)
	assert_almost_eq(ProduceRules.stock_at(out[0], 3, cow, 16.0), 1.5, 0.001)
	assert_almost_eq(ProduceRules.stock_at(out[0], 3, cow, 100.0), 3.0, 0.001, "capped")
	assert_almost_eq(ProduceRules.stock_at(out[0], 1, cow, 100.0), 1.0, 0.001, "fewer heads, lower cap")
	assert_eq(ProduceRules.stock_at(out[0], 3, cow, 4.0), 0.0, "never below nothing")
	var half := ProduceRules.take(out[0], 5, 3, cow, 16.0)
	assert_eq(int(half[1]), 1, "only whole units")
	assert_almost_eq(float(half[0][0]), 0.5, 0.001)
	# Hens: two eggs a hen kept.
	assert_eq(ProduceRules.cap(FaunaDef.find(&"chicken"), 10), 20.0)
	assert_eq(FaunaDef.find(&"chicken").produce_by, FaunaDef.BY_SELF)
	assert_eq(FaunaDef.find(&"sheep").produce, &"wool")


func test_herds_keep_produce_in_their_save() -> void:
	var h := FarmHerds.of(_farm)
	assert_false(h.differs())
	assert_eq(h.take(&"cow", 2, 30.0), 2)
	assert_eq(h.take(&"pig", 2, 30.0), 0)
	assert_true(h.differs(), "taking produce is a change")
	var saved := JSON.parse_string(JSON.stringify(h.to_save())) as Dictionary
	var again := FarmHerds.of(_farm)
	again.from_save(saved)
	assert_almost_eq(again.stock(&"cow", 36.0), 2.5, 0.001)
	assert_eq(again.stock(&"chicken", 36.0), 20.0, "an untouched coop is full")


func test_service_saves_only_changed_farms_and_loads_before_a_look() -> void:
	var fa := _service()
	fa.update([_farm.centre])
	assert_eq(fa.to_save(), {}, "untouched: nothing saved")
	fa.herds_of(_farm).died(&"cow")
	var saved := JSON.parse_string(JSON.stringify(fa.to_save())) as Dictionary
	assert_eq(int(saved["t/0"]["pens"]["cow"]), 2)
	var fresh := _service()
	fresh.from_save(saved)
	assert_eq(fresh.to_save().keys(), ["t/0"], "kept until looked at")
	fresh.update([_farm.centre])
	assert_eq(fresh.herds_of(_farm).count(&"cow"), 2)
	assert_eq(fresh.live_of(&"t/0").size(), FarmHerds.of(_farm).total() - 1, "the dead cow stays dead")

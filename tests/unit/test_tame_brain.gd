extends GutTest
## Castle stables (Phase 18 task 2): the stable in CastleLayout, TameBrain
## (a stable horse grazes at its stall, runs to the far side of the
## courtyard when frightened, never out of the castle) and horses in the
## garrison. See docs/design/horses.md, "Tame horses".

const SEEDS := [1, 2, 3, 5, 8, 13, 21, 99, 1234, 77777]


class CastleTerrain:
	extends CreatureTerrain
	var ground: CastleGround
	var level := 0.0

	func sample(x: float, z: float) -> Vector2:
		return Vector2(ground.height_at(x, z, level), 0.0)


var _site: CastleSite


func before_each() -> void:
	_site = _make_site(&"castle", 5)


func _make_site(style: StringName, layout_seed: int) -> CastleSite:
	var s := CastleSite.new()
	s.def = CastleDef.by_id(style)
	s.id = &"0_0"
	s.footprint = s.def.footprint
	s.layout_seed = layout_seed
	s.centre = Vector3(10.0, 20.0, -5.0)
	s.base = 20.0
	s.ground_high = 19.7
	s.ground_low = 17.0
	s.yaw = 0.7
	return s


func _sim() -> FaunaSim:
	var t := CastleTerrain.new()
	t.ground = CastleGround.new()
	t.ground.extra.append(_site)
	t.level = _site.ground_low
	var sim := FaunaSim.new(t)
	sim.castles = func(id: StringName) -> CastleSite: return _site if id == _site.id else null
	return sim


func _horse(sim: FaunaSim, n: int, group: int = 3) -> Creature:
	var p := _site.transform() * TameBrain.stall(_site.layout(), n)
	var c := sim.spawn(FaunaDef.find(&"horse"), 1.0, Vector3(p.x, _site.base, p.z), group)
	c.castle = _site.id
	return c


func _senses(c: Creature, dragon: Vector3) -> CreatureSenses:
	var s := CreatureSenses.new()
	s.castle = _site
	if dragon != Vector3.INF:
		s.dragon_pos = dragon
		s.dragon_dist = dragon.distance_to(c.position)
		s.dragon_id = 7
	return s


func _inside(p: Vector3) -> bool:
	var local := _site.transform().affine_inverse() * p
	return _site.layout().courtyard.grow(0.01).has_point(Vector3(local.x, 0.0, local.z))


# --- The stable in the layout ---------------------------------------------------

func test_content_has_stables() -> void:
	assert_eq(CastleDef.by_id(&"castle").stable, 6)
	assert_eq(CastleDef.by_id(&"fort").stable, 4)


func test_stable_spots_and_shed() -> void:
	for style: StringName in [&"castle", &"fort"]:
		var def := CastleDef.by_id(style)
		for layout_seed: int in SEEDS:
			var l := CastleLayout.build(def, layout_seed)
			var what := "%s seed %d" % [style, layout_seed]
			assert_eq(l.stable_spots.size(), def.stable, "%s: a spot per horse" % what)
			for p in l.stable_spots:
				assert_true(l.spots.has(p), "%s: on an open spot" % what)
				assert_gte(p.distance_to(l.gate), def.gate_width + CastleLayout.STABLE_CLEAR, "%s: away from the gate" % what)
				for q in l.catapult_spots:
					assert_gte(p.distance_to(q), CastleLayout.STABLE_CLEAR, "%s: away from the catapults" % what)
			assert_true(l.stable.has_volume(), "%s: a shed" % what)
			assert_almost_eq(l.stable.size.y, CastleLayout.STABLE_HEIGHT, 0.001)
			assert_true(l.stable.has_point(l.stable_spots[0] + Vector3.UP), "%s: over the first stall" % what)
			assert_false(l._hits_stone(l.stable), "%s: clear of walls, towers and the keep" % what)
			var c := l.courtyard.grow(0.01)
			assert_true(c.has_point(Vector3(l.stable.position.x, 0, l.stable.position.z)) and c.has_point(Vector3(l.stable.end.x, 0, l.stable.end.z)), "%s: in the courtyard" % what)
			# Stall n and the stall n + k share a spot, a little apart.
			assert_eq(TameBrain.stall(l, 0), l.stable_spots[0])
			assert_ne(TameBrain.stall(l, def.stable), l.stable_spots[0])


func test_stable_leaves_the_rest_of_the_layout_alone() -> void:
	var def := CastleDef.by_id(&"castle")
	var none := def.duplicate() as CastleDef
	none.stable = 0
	for layout_seed: int in SEEDS:
		var a := CastleLayout.build(def, layout_seed)
		var b := CastleLayout.build(none, layout_seed)
		assert_eq(a.spots, b.spots)
		assert_eq(a.catapult_spots, b.catapult_spots)
		assert_eq(a.gate_side, b.gate_side)
		assert_true(b.stable_spots.is_empty() and not b.stable.has_volume(), "no stable without horses")
	var c := CastleLayout.build(def, 77)
	assert_eq(c.stable_spots, CastleLayout.build(def, 77).stable_spots, "same seed, same stable")


func test_shed_is_in_the_mesh() -> void:
	var with: int = (CastleMeshes.build(_site).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var none := _make_site(&"castle", 5)
	none.def = _site.def.duplicate() as CastleDef
	none.def.stable = 0
	var without: int = (CastleMeshes.build(none).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	assert_eq(with - without, 4 * 30 + 36 + 30, "four posts, a roof (with its underside) and a hay rack")


# --- TameBrain ------------------------------------------------------------------

func test_calm_it_stays_by_the_stable() -> void:
	var sim := _sim()
	var c := _horse(sim, 0)
	var l := _site.layout()
	var shed := l.stable.get_center()
	for i in 600:  # a minute
		sim.step(0.1, [c.position], [], [])
	assert_ne(c.state, Creature.State.FLEE)
	assert_true(_inside(c.position), "still in the courtyard: %s" % c.describe())
	var local := _site.transform().affine_inverse() * c.position
	assert_lt(Vector2(local.x - shed.x, local.z - shed.z).length(), 14.0, "about the stable")


func test_a_dragon_drives_it_to_the_far_side_not_out() -> void:
	var sim := _sim()
	var c := _horse(sim, 0)
	# The dragon lands by the stable: the horse runs to the far side.
	var by := c.position + (c.position - _site.centre).normalized() * 6.0
	var s := _senses(c, by)
	CreatureBrain.think(c, s, 0.25)
	assert_eq(c.state, Creature.State.FLEE)
	assert_eq(c.spooked_by, by, "it saw it itself (the herd hears of it)")
	assert_true(_inside(c.goal), "it runs to a courtyard spot")
	assert_gt(Vector2(c.goal.x - by.x, c.goal.z - by.z).length(), _site.def.footprint * 0.6, "the far side")
	var dragons: Array[Dictionary] = [{"id": 7, "position": by, "length": 3.0}]
	var far := INF
	for i in 150:
		sim.step(0.1, [by], dragons, [])
		assert_true(_inside(c.position), "never out of the castle (%s)" % c.describe())
		far = Vector2(c.position.x - c.goal.x, c.position.z - c.goal.z).length()
	assert_lt(far, TameBrain.ARRIVE + 1.0, "it got there")
	assert_eq(c.state, Creature.State.FLEE)
	assert_almost_eq(c.speed, 0.0, 0.5, "and waits")
	# The dragon goes: back to grazing about the stable.
	for i in 50:
		sim.step(0.1, [c.position], [], [])
	assert_ne(c.state, Creature.State.FLEE, "calm again")


func test_far_dragon_does_not_scare_it() -> void:
	var c := Creature.new(1, FaunaDef.find(&"horse"), 1.0, _site.centre)
	c.castle = _site.id
	CreatureBrain.think(c, _senses(c, c.position + Vector3(200, 0, 0)), 0.25)
	assert_ne(c.state, Creature.State.FLEE)
	assert_eq(c.spooked_by, Vector3.INF)


func test_herd_alarm_and_hits_scare_it() -> void:
	var c := Creature.new(1, FaunaDef.find(&"horse"), 1.0, _site.centre)
	c.castle = _site.id
	var s := _senses(c, Vector3.INF)
	s.herd_alarm = _site.centre + Vector3(20, 0, 0)
	CreatureBrain.think(c, s, 0.25)
	assert_eq(c.state, Creature.State.FLEE, "the herd's alarm")
	assert_eq(c.spooked_by, Vector3.INF, "it did not see it itself")
	assert_lt(c.goal.x, _site.centre.x + 5.0, "away from the alarm")
	var d := Creature.new(2, FaunaDef.find(&"horse"), 1.0, _site.centre)
	d.castle = _site.id
	d.scared = 3.0
	d.effects.hit_from = _site.centre + Vector3(0, 0, -20)
	CreatureBrain.think(d, _senses(d, Vector3.INF), 0.25)
	assert_eq(d.state, Creature.State.FLEE, "hit")
	assert_true(_inside(d.goal), "still to a courtyard spot")


func test_without_its_castle_it_is_a_wild_horse() -> void:
	var c := Creature.new(1, FaunaDef.find(&"horse"), 1.0, Vector3.ZERO)
	c.castle = &"gone"
	var s := CreatureSenses.new()
	s.dragon_pos = Vector3(30, 0, 0)
	s.dragon_dist = 30.0
	CreatureBrain.think(c, s, 0.25)
	assert_eq(c.state, Creature.State.FLEE)
	assert_lt(c.want_dir.x, 0.0, "it runs straight away")

extends GutTest
## HumanBrain (spotting by size, alarm, chase, strike, morale), CastleGround
## (standing on a castle, walls block, the gate ramp) and humans in FaunaSim.
## See docs/design/humans.md, "Brain".


## Flat ground at the castle's lowest ground, with the castle on it.
class CastleTerrain:
	extends CreatureTerrain
	var ground: CastleGround
	var level := 0.0

	func sample(x: float, z: float) -> Vector2:
		return Vector2(ground.height_at(x, z, level), 0.0)


var _site: CastleSite


func before_each() -> void:
	_site = CastleSite.new()
	_site.def = CastleDef.by_id(&"fort")
	_site.id = &"0_0"
	_site.footprint = _site.def.footprint
	_site.layout_seed = 5
	_site.centre = Vector3(10.0, 20.0, -5.0)
	_site.base = 20.0
	_site.ground_high = 19.7
	_site.ground_low = 17.0
	_site.yaw = 0.7


func _world(local: Vector3) -> Vector3:
	var p := _site.transform() * local
	return Vector3(p.x, _site.base + local.y, p.z)


func _sim() -> FaunaSim:
	var t := CastleTerrain.new()
	t.ground = CastleGround.new()
	t.ground.extra.append(_site)
	t.level = _site.ground_low
	var sim := FaunaSim.new(t)
	sim.castles = func(id: StringName) -> CastleSite: return _site if id == _site.id else null
	return sim


func _footman(sim: FaunaSim, pos: Vector3, group: int = 1) -> Creature:
	var c := sim.spawn(HumanDef.by_id(&"footman"), 1.0, pos, group)
	c.castle = _site.id
	return c


func _senses(c: Creature, dragon: Vector3, length: float = 2.4) -> CreatureSenses:
	var s := CreatureSenses.new()
	s.dragon_pos = dragon
	s.dragon_dist = dragon.distance_to(c.position)
	s.dragon_length = length
	s.dragon_id = 7
	return s


func _dragon(pos: Vector3, length: float = 2.4) -> Array[Dictionary]:
	return [{"id": 7, "position": pos, "length": length}]


# --- CastleGround -------------------------------------------------------------

func test_ground_on_a_castle() -> void:
	var l := _site.layout()
	var spot := _world(l.spots[0])
	assert_almost_eq(CastleGround.stand(_site, spot.x, spot.z, 0.0), _site.base, 0.001, "the courtyard is the plinth's top")
	var wall: CastleSegment = l.of_kind(&"wall")[0]
	var on_wall := _world(wall.bounds.get_center())
	assert_almost_eq(CastleGround.stand(_site, on_wall.x, on_wall.z, 0.0), _site.base + wall.top(), 0.001, "a wall is a cliff")
	var keep: CastleSegment = l.of_kind(&"keep")[0]
	var in_keep := _world(keep.bounds.get_center())
	assert_almost_eq(CastleGround.stand(_site, in_keep.x, in_keep.z, 0.0), _site.base + keep.top(), 0.001, "so is the keep")
	var gate := _world(l.gate)
	assert_almost_eq(CastleGround.stand(_site, gate.x, gate.z, 0.0), _site.base, 0.001, "under the gate's lintel is open")
	var g := CastleGround.new()
	g.extra.append(_site)
	assert_almost_eq(g.height_at(500.0, 500.0, 3.0), 3.0, 0.001, "far away: the terrain")
	var size := CastleGround.ramp_size(_site)
	var half_way := _world(l.gate + l.gate_out * (_site.footprint * 0.5 - l.gate.length() + size.x * 0.5))
	assert_almost_eq(g.height_at(half_way.x, half_way.z, _site.ground_low), _site.base - size.y * 0.5, 0.01, "half way down the ramp")
	var beside := _world(l.gate + l.gate_out * (_site.footprint * 0.5 - l.gate.length() + 1.0) + Vector3(l.gate_out.z, 0, l.gate_out.x) * 8.0)
	assert_almost_eq(g.height_at(beside.x, beside.z, _site.ground_low), _site.ground_low, 0.01, "beside the ramp: the ground")


func test_walls_block_and_the_gate_lets_through() -> void:
	var sim := _sim()
	var l := _site.layout()
	# Walk straight at a wall from the courtyard: stopped at its foot.
	var wall: CastleSegment = null
	for w in l.of_kind(&"wall"):
		if w.side != l.gate_side:
			wall = w
			break
	var c := _footman(sim, _world(Vector3(wall.bounds.get_center().x, 0, wall.bounds.get_center().z) * 0.6))
	var to_wall := _world(wall.bounds.get_center()) - c.position
	c.want_dir = Vector3(to_wall.x, 0, to_wall.z).normalized()
	c.want_speed = 5.0
	for i in 60:
		CreatureMotion.step(c, sim.terrain, 0.1)
	assert_true(c.blocked, "the wall stops it")
	assert_almost_eq(c.position.y, _site.base, 0.01, "still on the courtyard")
	# Out of the gate and down the ramp to the ground.
	var out := _footman(sim, _world(l.gate - l.gate_out * 5.0))
	out.want_dir = l.gate_out.rotated(Vector3.UP, -_site.yaw)
	out.want_speed = 1.4
	for i in 300:
		CreatureMotion.step(out, sim.terrain, 0.1)
	assert_false(out.blocked, "walked out")
	assert_almost_eq(out.position.y, _site.ground_low, 0.01, "down on the ground")
	# And back in.
	out.want_dir = -out.want_dir
	for i in 300:
		CreatureMotion.step(out, sim.terrain, 0.1)
	assert_almost_eq(out.position.y, _site.base, 0.01, "back up in the courtyard")


func test_animals_cannot_climb_the_plinth() -> void:
	var sim := _sim()
	var deer := sim.spawn(ContentRegistry.get_def("fauna", &"deer") as FaunaDef, 1.0, _site.centre + Vector3(60, 0, 0))
	var to := _site.centre - deer.position
	deer.want_dir = Vector3(to.x, 0, to.z).normalized()
	deer.want_speed = 3.0
	for i in 400:
		CreatureMotion.step(deer, sim.terrain, 0.1)
	assert_false(_site.covers(deer.position.x, deer.position.z), "stays outside")


# --- Brain --------------------------------------------------------------------

func test_sight_scales_with_the_dragons_size() -> void:
	var h := HumanDef.by_id(&"footman")
	assert_almost_eq(HumanBrain.sight_range(h, 2.4), h.sight, 0.001)
	assert_almost_eq(HumanBrain.sight_range(h, 0.4), h.sight * HumanBrain.SIGHT_MIN, 0.001, "a hatchling: a third")
	assert_almost_eq(HumanBrain.sight_range(h, 10.0), h.sight * HumanBrain.SIGHT_MAX, 0.001)
	var c := Creature.new(1, h, 1.0, Vector3.ZERO)
	assert_true(HumanBrain.sees(c, _senses(c, Vector3(0, 0, -80))), "an adult at 80 m")
	assert_false(HumanBrain.sees(c, _senses(c, Vector3(0, 0, -40), 0.8)), "a hatchling at 40 m is missed")
	assert_true(HumanBrain.sees(c, _senses(c, Vector3(0, 0, -5), 0.8)), "but not right by it")
	c.position = Vector3(0, 0, -150)
	assert_false(HumanBrain.sees(c, _senses(c, Vector3(0, 0, -200))), "too far from home")


func test_alert_then_chase_then_strike() -> void:
	var c := Creature.new(1, HumanDef.by_id(&"footman"), 1.0, Vector3.ZERO)
	var s := _senses(c, Vector3(0, 0, -30))
	CreatureBrain.think(c, s, 0.25)
	assert_eq(c.state, Creature.State.ALERT, "stops on first sight")
	assert_true(c.shouted, "and shouts")
	assert_eq(c.target, -7)
	assert_eq(c.want_speed, 0.0)
	c.timer = 0.0
	CreatureBrain.think(c, s, 0.25)
	assert_eq(c.state, Creature.State.CHASE)
	assert_almost_eq(c.want_dir.z, -1.0, 0.01, "runs at it")
	assert_eq(c.want_speed, c.def.run_speed)
	c.position = Vector3(0, 0, -27.5)
	CreatureBrain.think(c, _senses(c, Vector3(0, 0, -30)), 0.25)
	assert_eq(c.state, Creature.State.ATTACK, "in reach (its sword and half the dragon)")


func test_a_high_dragon_is_watched_not_chased() -> void:
	var c := Creature.new(1, HumanDef.by_id(&"footman"), 1.0, Vector3.ZERO)
	var s := _senses(c, Vector3(10, 80, 0))
	s.dragon_above = 80.0
	CreatureBrain.think(c, s, 0.25)
	c.timer = 0.0
	CreatureBrain.think(c, s, 0.25)
	assert_eq(c.state, Creature.State.ALERT)
	assert_eq(c.want_speed, 0.0, "stands at home and watches")


func test_morale_breaks() -> void:
	var c := Creature.new(1, HumanDef.by_id(&"footman"), 1.0, Vector3.ZERO)
	var s := _senses(c, Vector3(0, 0, -10))
	c.health = c.def.health_for(1.0) * 0.5
	CreatureBrain.think(c, s, 0.25)
	assert_ne(c.state, Creature.State.FLEE, "half its health: a footman (morale 0.6) fights on")
	c.health = c.def.health_for(1.0) * 0.3
	CreatureBrain.think(c, s, 0.25)
	assert_eq(c.state, Creature.State.FLEE, "hurt past 1 - morale")
	assert_gt(c.want_dir.z, 0.9, "away from the dragon")
	var d := Creature.new(2, HumanDef.by_id(&"footman"), 1.0, Vector3.ZERO)
	var lost := _senses(d, Vector3(0, 0, -10))
	lost.group_lost = 0.7
	CreatureBrain.think(d, lost, 0.25)
	assert_eq(d.state, Creature.State.FLEE, "most of its group dead")
	var archer := Creature.new(3, HumanDef.by_id(&"archer"), 1.0, Vector3.ZERO)
	archer.health = archer.def.health_for(1.0) * 0.5
	CreatureBrain.think(archer, _senses(archer, Vector3(0, 0, -10)), 0.25)
	assert_eq(archer.state, Creature.State.FLEE, "archers (morale 0.4) break sooner")
	# Far from any dragon a broken human calms down and patrols again.
	c.timer = 0.0
	CreatureBrain.think(c, CreatureSenses.new(), 0.25)
	assert_ne(c.state, Creature.State.FLEE, "calm again")


func test_patrol_walks_courtyard_spots() -> void:
	var sim := _sim()
	var c := _footman(sim, _world(_site.layout().spots[3]))
	for i in 10:
		var spot := HumanBrain.next_spot(c, _site)
		assert_almost_eq(CastleGround.stand(_site, spot.x, spot.z, 0.0), _site.base, 0.001, "a spot is open courtyard")
	var s := CreatureSenses.new()
	s.castle = _site
	CreatureBrain.think(c, s, 0.25)
	assert_eq(c.state, Creature.State.PATROL)
	assert_ne(c.goal, Vector3.INF)
	assert_eq(c.want_speed, c.def.walk_speed)


func test_route_out_goes_by_the_gate() -> void:
	var sim := _sim()
	var l := _site.layout()
	var c := _footman(sim, _world(l.spots[0]))
	var outside := _world(-l.gate_out * 60.0)  # behind the back wall
	var dir := HumanBrain.route(c, _site, outside)
	var to_gate := _world(l.gate) - c.position
	assert_gt(dir.dot(Vector3(to_gate.x, 0, to_gate.z).normalized()), 0.5, "heads for the gate, not the back wall")


func test_the_alarm_reaches_the_castle() -> void:
	var sim := _sim()
	var l := _site.layout()
	var a := _footman(sim, _world(l.spots[0]), 1)
	var b := _footman(sim, _world(l.spots[l.spots.size() - 1]), 2)
	var stranger := sim.spawn(HumanDef.by_id(&"footman"), 1.0, _world(l.spots[1]), 3)  # of no castle
	var far := _footman(sim, _site.centre + Vector3(300, 0, 0), 4)
	var dragon := _world(l.gate + l.gate_out * 30.0)
	a.think_in = 0.0
	b.think_in = 9.0
	stranger.think_in = 9.0
	far.think_in = 9.0
	var events := sim.step(0.1, [dragon], _dragon(dragon), [])
	assert_true(events.any(func(e: Dictionary) -> bool: return e["type"] == "shout"), "a shout")
	assert_eq(b.alarm_id, 7, "the castle hears")
	assert_eq(b.alarm_pos, dragon)
	assert_eq(stranger.alarm_id, 0, "not someone of no castle")
	assert_eq(far.alarm_id, 0, "not beyond the alarm's reach")
	var s := CreatureSenses.new()
	s.castle = _site
	CreatureBrain.think(b, s, 0.25)
	assert_eq(b.state, Creature.State.CHASE, "runs to where the dragon was")


func test_armour_and_breath_resist() -> void:
	var sim := _sim()
	var c := _footman(sim, _site.centre)
	var full := c.health
	sim.damage(c.id, 10.0, -7)
	assert_almost_eq(c.health, full - 8.0, 0.001, "mail takes a fifth")
	var deer := sim.spawn(ContentRegistry.get_def("fauna", &"deer") as FaunaDef, 1.0, Vector3(500, 0, 0))
	var deer_full := deer.health
	sim.damage(deer.id, 10.0, -7)
	assert_almost_eq(deer.health, deer_full - 10.0, 0.001, "animals wear none")


func test_garrison_sallies_out_and_fights() -> void:
	var sim := _sim()
	var l := _site.layout()
	var group := sim.new_group()
	var men: Array[Creature] = []
	for i in 4:
		men.append(_footman(sim, _world(l.spots[(i * 5) % l.spots.size()]), group))
	var dragon := _world(l.gate + l.gate_out * (_site.footprint * 0.5 - l.gate.length() + CastleGround.ramp_size(_site).x + 12.0))
	dragon.y = _site.ground_low
	var bites := 0
	var inside_wall := false
	for i in 400:
		for e in sim.step(0.1, [dragon], _dragon(dragon), []):
			if e["type"] == "bite_dragon":
				bites += 1
		for m in men:
			if m.position.y > _site.base + 0.5:
				inside_wall = true
	assert_false(inside_wall, "nobody walked into a wall")
	assert_gt(bites, 4, "they came out by the gate and struck the dragon (%d)" % bites)
	var attacking := men.filter(func(m: Creature) -> bool: return m.state == Creature.State.ATTACK).size()
	assert_gt(attacking, 1, "most of them at it")
	# Kill three: the last one runs.
	for m in men.slice(0, 3):
		sim.damage(m.id, 1000.0, -7)
	for i in 10:
		sim.step(0.1, [dragon], _dragon(dragon), [])
	assert_eq(men[3].state, Creature.State.FLEE, "three of four dead breaks the last")


func test_a_human_player_is_no_foe_to_castle_humans() -> void:
	var sim := _sim()
	var c := _footman(sim, _world(Vector3(0, 0, 0)))
	var player := {"id": 8, "position": c.position + Vector3(0, 0, -10), "length": HumanBody.LENGTH, "egg": false, "human": true}
	var s := sim._sense(c, [player], [], {}, {})
	assert_eq(s.dragon_dist, INF, "a human player is one of them")
	var beast := {"id": 9, "position": c.position + Vector3(0, 0, -30), "length": 2.4, "egg": false}
	s = sim._sense(c, [player, beast], [], {}, {})
	assert_eq(s.dragon_id, 9, "a dragon near it is still its foe")
	var wolf := sim.spawn(FaunaDef.find(&"wolf"), 1.0, c.position + Vector3(20, 0, 0), 2)
	if wolf != null:
		s = sim._sense(wolf, [player], [], {}, {})
		assert_eq(s.dragon_id, 8, "animals do see a human player")


func test_round_walls_takes_a_corner_when_the_castle_is_in_the_way() -> void:
	var h := _site.footprint * 0.5
	var from := _world(Vector3(-h - 1.0, 0.0, 0.0))
	var to := _world(Vector3(h + 150.0, 0.0, 0.0))
	var way := HumanBrain.round_walls(_site, from, to)
	assert_ne(way, to, "behind the castle: not straight through the walls")
	var local := _site.transform().affine_inverse() * way
	var corner := h + HumanBrain.ROUND_MARGIN
	assert_almost_eq(absf(local.x), corner, 0.01, "a corner, ROUND_MARGIN out")
	assert_almost_eq(absf(local.z), corner, 0.01, "a corner, ROUND_MARGIN out")
	assert_lt(local.x, 0.0, "the near corner first")
	# From that corner the next is on the far side, then straight on.
	var next := HumanBrain.round_walls(_site, way, to)
	var ln := _site.transform().affine_inverse() * next
	assert_almost_eq(ln.x, corner, 0.01, "then the far corner on the same side")
	assert_almost_eq(ln.z, local.z, 0.01, "then the far corner on the same side")
	assert_eq(HumanBrain.round_walls(_site, next, to), to, "past the walls: straight on")


func test_round_walls_is_straight_when_clear() -> void:
	var h := _site.footprint * 0.5
	var from := _world(Vector3(-h - 1.0, 0.0, 0.0))
	var to := _world(Vector3(-h - 150.0, 0.0, 30.0))
	assert_eq(HumanBrain.round_walls(_site, from, to), to, "nothing in the way")
	assert_false(HumanBrain.segment_hits_square(Vector2(-5, 3), Vector2(5, 3), 2.0), "a line past the square misses")
	assert_true(HumanBrain.segment_hits_square(Vector2(-5, 1), Vector2(5, 1), 2.0), "a line through it hits")

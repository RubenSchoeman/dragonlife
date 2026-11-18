extends GutTest
## Phase 20 task 1: segment damage (CastleWalls), what a claw, breath or
## shot touches (CastleStrike), rubble ground and falls. See
## docs/design/castles.md, "Phase 20 addendum".

var _site: CastleSite


func before_each() -> void:
	_site = CastleSite.new()
	_site.def = CastleDef.by_id(&"castle")
	_site.id = &"0_0"
	_site.footprint = _site.def.footprint
	_site.layout_seed = 5
	_site.centre = Vector3(10.0, 20.0, -5.0)
	_site.base = 20.0
	_site.ground_high = 19.7
	_site.ground_low = 17.0
	_site.yaw = 0.7


func _wall() -> CastleSegment:
	return _site.layout().of_kind(&"wall")[0]


## World point at local `p`.
func _world(p: Vector3) -> Vector3:
	return _site.transform() * p


## A world point just outside `seg`'s outer face, at `height` over the plinth,
## and the yaw that faces the wall from there.
func _outside(seg: CastleSegment, gap: float, height: float) -> Array:
	var c := seg.bounds.get_center()
	var flat := Vector3(c.x, 0.0, c.z)
	var out: Vector3 = [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0)][seg.side]
	var half := absf(out.dot(seg.bounds.size)) * 0.5
	var at := flat + out * (half + gap) + Vector3.UP * height
	var w := _world(at)
	var to := _world(flat + Vector3.UP * height) - w
	return [w, atan2(-to.x, -to.z), to.normalized()]


func test_damage_breaks_at_full_health() -> void:
	var w := CastleWalls.new(&"0_0")
	var seg := _wall()
	assert_almost_eq(w.health_of(seg), _site.def.wall_health, 0.001)
	assert_false(w.hit(seg, seg.health * 0.6))
	assert_eq(w.version, 1)
	assert_almost_eq(w.health_of(seg), seg.health * 0.4, 0.001)
	assert_true(w.hit(seg, seg.health * 0.6), "the hit that empties it breaks it")
	assert_true(w.is_broken(seg))
	assert_false(w.hit(seg, 10.0), "a broken segment takes no more")
	assert_eq(w.broken(_site.layout()), {seg.index: true})
	assert_almost_eq(w.health_of(seg), 0.0, 0.001)


func test_stone_ratios_are_data() -> void:
	assert_almost_eq(AbilityDef.load_by_id(&"fire_breath").stone_ratio, 1.0, 0.001)
	assert_almost_eq(AbilityDef.load_by_id(&"rock_spit").stone_ratio, 2.0, 0.001)
	assert_almost_eq(AbilityDef.load_by_id(&"arrow").stone_ratio, 0.0, 0.001, "arrows do not hurt stone")
	for def: CastleDef in ContentRegistry.all("castles"):
		assert_between(def.claw_ratio, 0.01, 1.0, "%s: claws hurt stone a little" % def.id)


func test_claw_reaches_a_wall_in_front() -> void:
	var def := DragonDef.load_by_id(&"fire")
	var seg := _wall()
	var o: Array = _outside(seg, 1.0, 1.5)
	var hit := CastleStrike.claw_segments(_site, def, o[0], o[1])
	assert_has(hit, seg, "facing the wall 1 m off")
	hit = CastleStrike.claw_segments(_site, def, o[0], wrapf(float(o[1]) + PI, -PI, PI))
	assert_does_not_have(hit, seg, "facing away")
	var far: Array = _outside(seg, def.claw_reach + 2.0, 1.5)
	assert_does_not_have(CastleStrike.claw_segments(_site, def, far[0], far[1]), seg, "out of reach")


func test_breath_and_splash_reach_a_wall() -> void:
	var ab := AbilityDef.load_by_id(&"fire_breath")
	var seg := _wall()
	var o: Array = _outside(seg, 6.0, 3.0)
	assert_has(CastleStrike.cone_segments(_site, ab, o[0], o[2]), seg, "breathing at it from 6 m")
	assert_does_not_have(CastleStrike.cone_segments(_site, ab, o[0], -(o[2] as Vector3)), seg, "breathing away")
	var face: Array = _outside(seg, 0.5, 3.0)
	assert_has(CastleStrike.splash_segments(_site, face[0], 1.5), seg, "a rock landing beside it")
	_site.broken[seg.index] = true
	assert_does_not_have(CastleStrike.splash_segments(_site, face[0], 1.5), seg, "rubble is not hit again")


func test_shots_stop_inside_stone() -> void:
	var seg := _wall()
	assert_true(CastleStrike.solid_at(_site, _world(seg.bounds.get_center())), "inside the wall")
	assert_true(CastleStrike.solid_at(_site, _world(Vector3(0.0, -0.5, 0.0))), "inside the plinth")
	assert_false(CastleStrike.solid_at(_site, _world(Vector3(0.0, seg.top() + 5.0, 0.0))), "over the courtyard")
	_site.broken[seg.index] = true
	assert_false(CastleStrike.solid_at(_site, _world(seg.bounds.get_center())), "a broken wall lets shots by")


func test_rubble_is_the_ground_after_a_break() -> void:
	var seg := _wall()
	var top := _world(seg.top_middle())
	assert_almost_eq(CastleGround.stand(_site, top.x, top.z, 0.0), _site.base + seg.top(), 0.001, "on the wall")
	_site.broken[seg.index] = true
	var low := CastleGround.stand(_site, top.x, top.z, 0.0)
	assert_lt(low, _site.base + seg.top() - 3.0, "the wall is gone")
	assert_gte(low, _site.base, "on the rubble or the plinth")
	var heap := 0.0
	for r in _site.rubble(seg):
		heap = maxf(heap, r.end.y)
	assert_lte(low, _site.base + heap + 0.001, "no higher than the heap")
	assert_same(_site.rubble(seg), _site.rubble(seg), "rubble is cached")


func test_fall_damage() -> void:
	assert_almost_eq(CastleStrike.fall_damage(2.0, 100.0), 0.0, 0.001, "a short drop is safe")
	assert_almost_eq(CastleStrike.fall_damage(CastleStrike.SAFE_FALL + 4.0, 100.0), 40.0, 0.001)
	assert_almost_eq(CastleStrike.fall_damage(9.0, 200.0), 2.0 * CastleStrike.fall_damage(9.0, 100.0), 0.001, "a share of full health")


func test_over_a_segment() -> void:
	var seg := _wall()
	assert_true(CastleStrike.over(_site, seg, _world(seg.top_middle())))
	assert_false(CastleStrike.over(_site, seg, _world(Vector3.ZERO)), "the courtyard's middle")

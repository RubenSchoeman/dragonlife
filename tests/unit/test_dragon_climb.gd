extends GutTest
## DragonClimb and DragonMotion's climbing (CLING): grabs a steep surface it
## walks or flies into with forward held, crawls over it, tops out, perches
## at a trunk's top, lets go with flap or descend, slips off when it may no
## longer climb; trunk surfaces; stamina. See docs/design/climbing.md.

const DT := 1.0 / 60.0


func _def() -> DragonDef:
	return DragonDef.load_by_id(&"fire")


## A wall to the -z side of the body (normal +z), `gap` away.
func _wall(gap: float = DragonClimb.HOLD, normal: Vector3 = Vector3(0, 0, 1)) -> Dictionary:
	return {"gap": gap, "normal": normal.normalized(), "at_y": 0.0, "top": INF}


func _keys(forward: float, side: float = 0.0) -> DragonInput:
	var i := DragonInput.new()
	i.move = Vector2(side, forward)
	return i


## A dragon facing -z (yaw 0), on the wall.
func _climber() -> DragonMotion:
	var m := DragonMotion.new(_def())
	m.surface = _wall()
	m.step(_keys(1.0), true, -10.0, DT)
	assert_eq(m.mode, DragonMode.CLING, "grabbed the wall")
	return m


func test_grabs_only_steep_close_surfaces_it_faces_with_forward_held() -> void:
	var facing := Vector3(0, 0, -1)
	assert_true(DragonClimb.grabs(_wall(0.3), facing, Vector2(0, 1)), "walking into a wall")
	assert_false(DragonClimb.grabs(_wall(0.3), facing, Vector2(0, 0)), "no forward key")
	assert_false(DragonClimb.grabs(_wall(0.3), Vector3(1, 0, 0), Vector2(0, 1)), "facing along it")
	assert_false(DragonClimb.grabs(_wall(1.5), facing, Vector2(0, 1)), "too far off")
	assert_false(DragonClimb.grabs({}, facing, Vector2(0, 1)), "nothing there")
	assert_false(DragonClimb.grabs(_wall(0.3, Vector3(0, 1, 1)), facing, Vector2(0, 1)), "45° is walked up")
	assert_true(DragonClimb.grabs(_wall(0.3, Vector3(0, 0.5, 1)), facing, Vector2(0, 1)), "63° is climbed")
	assert_true(DragonClimb.grabs(_wall(0.3, Vector3(0, -0.5, 1)), facing, Vector2(0, 1)), "an overhang")


func test_wants_probe_only_when_it_could_matter() -> void:
	assert_true(DragonClimb.wants_probe(DragonMode.CLING, Vector2.ZERO))
	assert_true(DragonClimb.wants_probe(DragonMode.GROUND, Vector2(0, 1)))
	assert_true(DragonClimb.wants_probe(DragonMode.AIR, Vector2(0, 1)))
	assert_false(DragonClimb.wants_probe(DragonMode.GROUND, Vector2(1, 0)), "only sideways")
	assert_false(DragonClimb.wants_probe(DragonMode.SWIM, Vector2(0, 1)), "swimming")


func test_crawls_up_down_and_across_at_climb_speed() -> void:
	var m := _climber()
	var speed := m.def.climb_speed
	m.step(_keys(1.0), false, -10.0, DT)
	assert_almost_eq(m.velocity.y, speed, 0.01, "up")
	assert_almost_eq(m.velocity.x, 0.0, 0.01)
	m.step(_keys(-1.0), false, -10.0, DT)
	assert_almost_eq(m.velocity.y, -speed, 0.01, "down")
	m.step(_keys(0.0, 1.0), false, -10.0, DT)
	assert_almost_eq(m.velocity.x, speed, 0.01, "D goes right (+x facing -z)")
	m.step(_keys(0.0), false, -10.0, DT)
	assert_almost_eq(m.velocity.length(), 0.0, 0.01, "hangs still")
	var sprint := _keys(1.0)
	sprint.sprint = true
	m.step(sprint, false, -10.0, DT)
	assert_almost_eq(m.velocity.y, speed * DragonClimb.SPRINT, 0.01, "sprints up")


func test_held_at_the_gap_and_faces_the_wall() -> void:
	var m := _climber()
	m.surface = _wall(1.0)
	m.step(_keys(0.0), false, -10.0, DT)
	assert_lt(m.velocity.z, 0.0, "pulled in toward the wall")
	m.surface = _wall(DragonClimb.HOLD, Vector3(1, 0, 0))  # the wall is now to the -x side
	for i in 120:
		m.step(_keys(0.0), false, -10.0, DT)
	assert_true(m.forward().is_equal_approx(Vector3(-1, 0, 0)), "turned to face it")


func test_under_a_roof_up_is_the_way_it_faces() -> void:
	var u := DragonClimb.up_along(Vector3(0, -1, 0), Vector3(0, 0, -1))
	assert_true(u.is_equal_approx(Vector3(0, 0, -1)))
	assert_almost_eq(DragonClimb.pitch_of(Vector3(0, 0, 1)), PI * 0.5, 0.001, "a wall")
	assert_almost_eq(DragonClimb.pitch_of(Vector3(0, -1, 0)), DragonClimb.MAX_PITCH, 0.001, "capped under a roof")


func test_stands_up_where_the_surface_becomes_a_floor() -> void:
	var m := _climber()
	m.surface = _wall(DragonClimb.HOLD, Vector3(0, 1, 0.2))
	m.step(_keys(1.0), false, -10.0, DT)
	assert_eq(m.mode, DragonMode.GROUND)


func test_climbing_down_onto_the_ground_stands() -> void:
	var m := _climber()
	m.step(_keys(-1.0), true, -10.0, DT)
	assert_eq(m.mode, DragonMode.GROUND)


func test_tops_out_over_a_ledge() -> void:
	var m := _climber()
	m.step(_keys(1.0), false, -10.0, DT)  # holding the wall: knows its normal
	var s := _wall()
	s["ledge"] = true
	m.surface = s
	m.mantle_rise = 1.5
	m.step(_keys(1.0), false, -10.0, DT)
	assert_eq(m.mode, DragonMode.CLING, "hauling itself up")
	assert_almost_eq(m.velocity.y, m.def.climb_speed * DragonClimb.HAUL_UP, 0.01, "straight up at about climb speed, not thrown")
	assert_lt(m.velocity.z, 0.0, "pressed to the wall")
	var risen := 0.0
	var t := 0.0
	while m.velocity.y > 0.0 and t < 3.0:
		risen += m.velocity.y * DT
		m.step(_keys(1.0), false, -10.0, DT)
		t += DT
	assert_almost_eq(risen, 1.5 + DragonClimb.MANTLE_CLEAR, 0.1, "rises until the feet clear the ledge")
	assert_gt(t, 0.5, "a haul, not a hop (%.2f s up)" % t)
	assert_lt(m.velocity.z, -DragonClimb.MANTLE_IN * 0.9, "then on onto the ledge")
	for i in 60:
		m.step(_keys(1.0), true, -10.0, DT)
		if m.mode != DragonMode.CLING:
			break
	assert_eq(m.mode, DragonMode.GROUND, "stands on the top")


func test_flap_pushes_off_and_descend_drops() -> void:
	var m := _climber()
	var flap := _keys(0.0)
	flap.flap = true
	m.step(flap, false, -10.0, DT)
	assert_eq(m.mode, DragonMode.AIR)
	assert_almost_eq(m.velocity.z, DragonClimb.PUSH_OFF, 0.5, "off the wall")
	m.surface = _wall()
	m.step(_keys(1.0), false, -10.0, DT)
	assert_eq(m.mode, DragonMode.AIR, "no grabbing again straight away")
	m = _climber()
	var down := _keys(0.0)
	down.descend = true
	m.step(down, false, -10.0, DT)
	assert_eq(m.mode, DragonMode.AIR)


func test_grabbing_with_flap_held_does_not_push_off() -> void:
	var m := DragonMotion.new(_def())
	m.mode = DragonMode.AIR
	m.surface = _wall()
	var keys := _keys(1.0)
	keys.flap = true
	m.step(keys, false, -10.0, DT)
	m.step(keys, false, -10.0, DT)
	assert_eq(m.mode, DragonMode.CLING, "flap must be pressed again to push off")


func test_slips_off_when_exhausted_or_the_wall_is_lost() -> void:
	var m := _climber()
	m.climb_allowed = false
	m.step(_keys(1.0), false, -10.0, DT)
	assert_eq(m.mode, DragonMode.AIR, "exhausted: slips off")
	m = _climber()
	m.surface = {}
	m.step(_keys(1.0), false, -10.0, DT)
	assert_eq(m.mode, DragonMode.AIR, "nothing left to hold")
	var n := DragonMotion.new(_def())
	n.climb_allowed = false
	n.surface = _wall()
	n.step(_keys(1.0), true, -10.0, DT)
	assert_eq(n.mode, DragonMode.GROUND, "may not climb: does not grab")


func test_trunk_surface_and_perch_at_its_top() -> void:
	var base := Vector3(10, 0, 0)
	var s := DragonClimb.trunk_surface(Vector3(12, 3, 0), base, 1.0, 8.0, 0.5)
	assert_almost_eq(float(s["gap"]), 2.0 - DragonClimb.TRUNK_RADIUS - 0.5, 0.001)
	assert_true((s["normal"] as Vector3).is_equal_approx(Vector3(1, 0, 0)), "out from the axis")
	assert_true(DragonClimb.trunk_surface(Vector3(12, 12, 0), base, 1.0, 8.0, 0.5).is_empty(), "above the wood")
	var at_top := DragonClimb.trunk_surface(Vector3(12, 8.0 - DragonClimb.PERCH, 0), base, 1.0, 8.0, 0.5)
	var v := DragonClimb.velocity(at_top, Vector3(-1, 0, 0), Vector2(0, 1), 3.0)
	assert_almost_eq(v.y, 0.0, 0.001, "perched: no higher")
	v = DragonClimb.velocity(at_top, Vector3(-1, 0, 0), Vector2(0, -1), 3.0)
	assert_lt(v.y, 0.0, "can climb down again")


func test_nearer_picks_the_smaller_gap() -> void:
	var a := _wall(0.5)
	var b := _wall(0.2)
	assert_eq(DragonClimb.nearer(a, b), b)
	assert_eq(DragonClimb.nearer({}, a), a)
	assert_eq(DragonClimb.nearer(a, {}), a)


func test_climbing_costs_stamina() -> void:
	var def := _def()
	assert_eq(VitalsActivity.of(def, DragonMode.CLING, false, 0.0, 0.0), VitalsActivity.HANG)
	assert_eq(VitalsActivity.of(def, DragonMode.CLING, false, 0.0, def.climb_speed), VitalsActivity.CLIMB)
	assert_eq(VitalsActivity.of(def, DragonMode.CLING, false, 0.0, def.climb_speed * DragonClimb.SPRINT), VitalsActivity.CLIMB_SPRINT)
	assert_gt(VitalsActivity.stamina_cost(def, VitalsActivity.CLIMB), 0.0)
	assert_gt(VitalsActivity.stamina_cost(def, VitalsActivity.CLIMB_SPRINT), VitalsActivity.stamina_cost(def, VitalsActivity.CLIMB))
	assert_gt(VitalsActivity.stamina_cost(def, VitalsActivity.HANG), 0.0, "hanging still is not rest")


func test_server_refuses_an_exhausted_climb() -> void:
	var a := DragonState.new()
	var b := DragonState.new()
	a.mode = DragonMode.CLING
	b.mode = DragonMode.CLING
	assert_true(MoveCheck.climb_ok(0.2, a, b, 3.0), "the news has not reached the client yet")
	assert_false(MoveCheck.climb_ok(2.0, a, b, 3.0), "still climbing exhausted")
	assert_true(MoveCheck.climb_ok(2.0, a, b, 0.0), "hanging on")
	assert_true(MoveCheck.climb_ok(-1.0, a, b, 3.0), "not exhausted")


# --- Steps on rough ground (fix/movement-smoothness, owner 2026-12-29) ------

func test_a_step_is_judged_against_the_slope() -> void:
	var hill := Vector3(-sin(deg_to_rad(40.0)), cos(deg_to_rad(40.0)), 0.0)  # rises toward +X
	var ahead := Vector3(2.0, 0.0, 0.0)
	assert_almost_eq(DragonClimb.step_height(2.0, ahead, hill), 2.0 - 2.0 * tan(deg_to_rad(40.0)), 0.001,
			"running up a hill, the hill is no step")
	assert_almost_eq(DragonClimb.step_height(1.0, ahead, Vector3.UP), 1.0, 0.001, "on flat ground: the rise")
	assert_almost_eq(DragonClimb.step_height(1.0, -ahead, hill), 1.0, 0.001, "downhill counts no less")
	assert_almost_eq(DragonClimb.step_height(1.0, ahead, Vector3.ZERO), 1.0, 0.001, "no ground under it")


func test_a_low_ledge_is_a_step_and_a_tall_one_a_wall() -> void:
	var leg := 1.5
	var face := {"gap": 0.3, "normal": Vector3(-0.9, 0.42, 0.0).normalized(), "at_y": 1.0, "top": INF}
	assert_false(DragonClimb.is_step(face, leg), "no floor found over it: a wall")
	face["step"] = 0.6
	assert_true(DragonClimb.is_step(face, leg), "knee high: a step")
	face["step"] = DragonClimb.STEP * leg + 0.1
	assert_false(DragonClimb.is_step(face, leg), "higher than the legs reach: climb it")
	face["step"] = 0.6
	assert_false(DragonClimb.is_step(face, 0.5), "a hatchling's legs are shorter (a ratio)")


func test_a_step_up_clears_the_ledge() -> void:
	var g := 22.0
	var v := DragonClimb.step_speed(1.0, g)
	assert_almost_eq(v * v / (2.0 * g), 1.0 + DragonClimb.STEP_CLEAR, 0.001)


func test_running_into_a_step_hops_up_it_without_grabbing() -> void:
	var m := DragonMotion.new(_def())
	m.mode = DragonMode.GROUND
	m.yaw = -PI * 0.5  # east
	var input := DragonInput.new()
	input.look_yaw = m.yaw
	input.move = Vector2(0.0, 1.0)
	m.surface = {"gap": 0.4, "normal": Vector3(-0.9, 0.42, 0.0).normalized(), "at_y": 1.0, "top": INF, "step": 0.5, "step_rise": 1.2}
	m.step(input, true, 0.0, 1.0 / 60.0)
	assert_eq(m.mode, DragonMode.GROUND, "it stays on its feet")
	assert_almost_eq(m.velocity.y, DragonClimb.step_speed(1.2, m.def.gravity), 0.001, "it hops the full rise")
	assert_almost_eq(m.yaw, -PI * 0.5, 0.001, "still facing the way it goes")
	for i in 20:
		m.surface = {}
		m.step(input, false, 0.0, 1.0 / 60.0)
	assert_eq(m.mode, DragonMode.GROUND, "the hop is no fall: the wings stay folded")
	m.surface = {"gap": 0.4, "normal": Vector3(-0.9, 0.42, 0.0).normalized(), "at_y": 1.0, "top": INF}
	m.step(input, true, 0.0, 1.0 / 60.0)
	assert_eq(m.mode, DragonMode.CLING, "a face with no step over it is still a wall to climb")


func test_the_slope_under_the_feet_seen_from_behind_is_no_roof() -> void:
	# From the owner's movelog (2026-12-29): the "ceiling" the physics
	# reported for one tick while sprinting up a slope, at the feet.
	var flipped := Vector3(-0.245, -0.760, 0.602).normalized()
	assert_false(DragonClimb.is_roof(flipped, -1.2), "touching at the feet: the slope turned over")
	assert_true(DragonClimb.is_roof(flipped, 0.9), "touching over the back: a roof")
	assert_true(DragonClimb.is_roof(Vector3.DOWN, 1.3), "a flat cave roof over the head")
	assert_false(DragonClimb.is_roof(Vector3(1.0, 0.0, 0.0), 0.5), "a wall is no roof")

extends GutTest
## Gecko climbing (docs/design/gecko_climb.md), task 2: the look steers over
## a surface, the body faces its heading along it, roofs are grabbed and held
## upside down, the capsule's reach, blended normals round corners and
## curves, the body's orientation, and the climb frame in the network state.

const DT := 1.0 / 60.0
const WALL := Vector3(0, 0, 1)  # a wall to the -z side, facing +z


func _def() -> DragonDef:
	return DragonDef.load_by_id(&"fire")


func _surface(normal: Vector3, gap: float = DragonClimb.HOLD) -> Dictionary:
	return {"gap": gap, "normal": normal.normalized(), "at_y": 0.0, "top": INF}


## Keys held and the camera looking along `look_yaw` at `look_pitch` (as the
## player controller sends them: 0 = the orbit's rest).
func _held(forward: float, side: float = 0.0, look_yaw: float = 0.0, look_pitch: float = 0.0) -> DragonInput:
	var i := DragonInput.new()
	i.move = Vector2(side, forward)
	i.look_yaw = look_yaw
	i.look_pitch = look_pitch
	return i


func _climber(normal: Vector3 = WALL) -> DragonMotion:
	var m := DragonMotion.new(_def())
	m.surface = _surface(normal)
	m.start_cling()
	m.step(_held(0.0), false, -10.0, DT)
	assert_eq(m.mode, DragonMode.CLING)
	return m


func test_looking_at_a_wall_from_behind_steers_up_it() -> void:
	var look := DragonInput.new().view_direction()  # the orbit at rest: a little down
	assert_lt(look.y, 0.0)
	var f := DragonClimb.forward_on(WALL, look, Vector3.UP)
	assert_almost_eq(f.y, 1.0, 0.01, "into the wall folds onto up")
	var down := DragonClimb.forward_on(WALL, Vector3(0, -0.95, -0.3).normalized(), Vector3.UP)
	assert_lt(down.y, -0.9, "looking down the wall steers down it")
	var side := DragonClimb.forward_on(WALL, Vector3(1, 0, -0.2).normalized(), Vector3.UP)
	assert_gt(side.x, 0.9, "looking along the wall steers along it")


func test_along_a_roof_the_look_steers_that_way() -> void:
	var roof := Vector3.DOWN
	var f := DragonClimb.forward_on(roof, Vector3(1, -0.3, 0).normalized(), Vector3(0, 0, -1))
	assert_almost_eq(f.x, 1.0, 0.01)
	var up := DragonClimb.forward_on(roof, Vector3.UP, Vector3(0, 0, -1))
	assert_almost_eq(up.z, -1.0, 0.01, "looking straight up into it keeps the heading")


func test_crawling_turns_the_body_toward_the_look_and_strafes_with_a_d() -> void:
	var m := _climber()
	assert_almost_eq(m.climb_heading.y, 1.0, 0.01, "starts heading up the wall")
	# Look along the wall to the right (east) and crawl: it goes east and
	# the heading turns that way.
	for i in 60:
		m.step(_held(1.0, 0.0, -PI * 0.5 + 0.2), false, -10.0, DT)
	assert_gt(m.velocity.x, m.def.climb_speed * 0.9, "W crawls where it looks")
	assert_gt(m.climb_heading.x, 0.9, "the body turned to face along the wall")
	assert_almost_eq(m.climb_heading.dot(WALL), 0.0, 0.01, "the heading lies on the wall")
	assert_almost_eq(m.yaw, 0.0, 0.01, "the yaw still faces into the wall")
	# D strafes: down the wall (right of east, on a wall facing +z).
	m.step(_held(0.0, 1.0, -PI * 0.5 + 0.2), false, -10.0, DT)
	assert_lt(m.velocity.y, -m.def.climb_speed * 0.9)
	var keep := m.climb_heading
	m.step(_held(0.0, 0.0, 2.0), false, -10.0, DT)
	assert_almost_eq(m.climb_heading.distance_to(keep), 0.0, 0.001, "still, looking round does not turn it")


func test_hangs_under_a_roof_and_crawls_along_it() -> void:
	var m := _climber(Vector3.DOWN)
	for i in 30:
		m.step(_held(1.0, 0.0, PI * 0.5), false, -10.0, DT)  # looking west
	assert_eq(m.mode, DragonMode.CLING, "holds the roof")
	assert_lt(m.velocity.x, -m.def.climb_speed * 0.8, "crawls west under it")
	assert_almost_eq(m.velocity.y, 0.0, 0.3, "no gravity")
	assert_almost_eq(DragonClimb.pitch_of(Vector3.DOWN), PI, 0.001, "lies flat upside down")


func test_grabs_a_roof_it_flies_up_into_or_is_pressed_against() -> void:
	var roof := _surface(Vector3.DOWN, 0.2)
	var f := Vector3(0, 0, -1)
	assert_false(DragonClimb.grabs(roof, f, Vector2(0, 1)), "not just passing under it")
	assert_true(DragonClimb.grabs(roof, f, Vector2(0, 1), Vector3(0, 3, -2)), "flying up into it")
	var pressed := roof.duplicate()
	pressed["pressed"] = true
	assert_true(DragonClimb.grabs(pressed, f, Vector2(0, 1)), "pushed up against it")
	assert_false(DragonClimb.grabs(pressed, f, Vector2.ZERO), "forward held")


func test_flap_pushes_down_off_a_roof() -> void:
	var v := DragonClimb.push_off(Vector3.DOWN)
	assert_lt(v.y, -2.0, "away from the roof, not into it")
	assert_gt(DragonClimb.push_off(WALL).y, 0.0, "off a wall: out and up as before")


func test_capsule_reach_along_a_ray() -> void:
	assert_almost_eq(DragonClimb.capsule_extent(Vector3(1, 0, 0), 0.5, 1.5), 0.5, 0.001, "its side")
	assert_almost_eq(DragonClimb.capsule_extent(Vector3.UP, 0.5, 1.5), 1.5, 0.001, "its top")
	assert_almost_eq(DragonClimb.capsule_extent(Vector3.DOWN, 0.5, 1.5), 1.5, 0.001, "its bottom")
	var slant := DragonClimb.capsule_extent(Vector3(1, 1, 0).normalized(), 0.5, 1.5)
	assert_almost_eq(slant, 0.5 * sqrt(2.0), 0.001, "a slant hits the side below the cap")
	var steep := DragonClimb.capsule_extent(Vector3(0.2, 1, 0).normalized(), 0.5, 1.5)
	assert_between(steep, 1.0, 1.5, "a steep ray ends in the cap")


func test_blended_normals_round_a_corner_skip_the_floor() -> void:
	var wall := _surface(WALL, 0.1)
	var roof := _surface(Vector3.DOWN, 0.2)
	var b := DragonClimb.blended([wall, roof] as Array[Dictionary])
	var n: Vector3 = b["normal"]
	assert_almost_eq(float(b["gap"]), 0.1, 0.001, "the nearest's gap")
	assert_true(n.z > 0.3 and n.y < -0.3, "between the wall and the roof (%s)" % n)
	var far := DragonClimb.blended([wall, _surface(Vector3.DOWN, 1.5)] as Array[Dictionary])
	assert_almost_eq((far["normal"] as Vector3).distance_to(WALL), 0.0, 0.001, "far ones do not count")
	var foot := DragonClimb.blended([wall, _surface(Vector3.UP, 0.15)] as Array[Dictionary])
	assert_almost_eq((foot["normal"] as Vector3).distance_to(WALL), 0.0, 0.001, "the ground at its foot does not tip it")
	assert_true(DragonClimb.blended([] as Array[Dictionary]).is_empty())


func test_body_basis_lies_on_the_surface_facing_the_heading() -> void:
	var b := ClimbPose.body_basis(WALL, Vector3(1, 0, 0))
	assert_almost_eq(b.y.distance_to(WALL), 0.0, 0.001, "back out of the wall")
	assert_almost_eq((-b.z).distance_to(Vector3(1, 0, 0)), 0.0, 0.001, "head along the heading")
	assert_almost_eq(b.determinant(), 1.0, 0.001)
	var up := ClimbPose.body_basis(WALL, Vector3.UP)
	assert_true(up.is_equal_approx(Basis(Vector3.RIGHT, PI * 0.5)), "heading up a wall is the old pitch")
	var roof := ClimbPose.body_basis(Vector3.DOWN, Vector3(0, 0, -1))
	assert_almost_eq(ClimbPose.gravity_in(roof).y, 1.0, 0.001, "upside down: world down is the body's up")


func test_the_state_carries_the_climb_frame() -> void:
	var a := DragonState.new()
	a.mode = DragonMode.CLING
	a.yaw = 0.7
	a.climb_normal = Vector3(0.3, -0.8, 0.5).normalized()
	a.climb_heading = DragonClimb.heading_on(a.climb_normal, Vector3(1, 0, 0))
	var b := DragonState.unpack(a.pack())
	assert_lt(b.climb_normal.angle_to(a.climb_normal), 0.03, "normal within 2°")
	assert_lt(b.climb_heading.angle_to(a.climb_heading), 0.04, "heading within 2°")
	for n: Vector3 in [Vector3.UP, Vector3.DOWN, WALL, Vector3(-1, 0, 0), Vector3(-0.2, -0.3, -0.9).normalized()]:
		assert_lt(DragonState.oct_decode(DragonState.oct_encode(n)).angle_to(n), 0.03, "octahedral %s" % n)
	var none := DragonState.unpack(DragonState.new().pack())
	assert_eq(none.climb_normal, Vector3.ZERO, "not climbing: zero")
	assert_eq(none.climb_heading, Vector3.ZERO)


func test_the_head_reads_the_look_in_the_bodys_frame() -> void:
	# Climbing a wall facing +z's wall (heading up): looking up the wall is
	# straight ahead for the head, looking out from it is up.
	var body := ClimbPose.body_basis(WALL, Vector3.UP)
	var ahead := DragonAnimator.look_in(body, Vector3.UP)
	assert_almost_eq(ahead.x, 0.0, 0.01)
	assert_almost_eq(ahead.y, 0.0, 0.01)
	var out := DragonAnimator.look_in(body, WALL)
	assert_almost_eq(out.y, PI * 0.5, 0.01, "away from the wall is the head's up")
	# Under a roof heading north (upside down), east is to its left.
	var roof := ClimbPose.body_basis(Vector3.DOWN, Vector3(0, 0, -1))
	var east := DragonAnimator.look_in(roof, Vector3(1, 0, 0))
	assert_almost_eq(east.x, PI * 0.5, 0.01, "upside down, east is the body's left (+ yaw)")
	assert_almost_eq(DragonAnimator.look_in(Basis.IDENTITY, CameraFrame.dir(1.0, 0.3)).distance_to(Vector2(1.0, 0.3)), 0.0, 0.001,
			"standing level: the old relative look")


func test_the_head_reaches_further() -> void:
	assert_almost_eq(DragonAnimator.LOOK_YAW_MAX, 2.1, 0.001, "120° to each side")
	assert_gt(DragonAnimator.LOOK_PITCH_MAX, 1.2)
	assert_gt(DragonAnimator.LOOK_GIVE_UP, DragonAnimator.LOOK_YAW_MAX + 0.5)


## Owner play-test 2026-12-28: easing the held normal between two nearly
## equal directions logged "axis must be normalized" (Vector3.slerp).
func test_easing_a_normal_is_safe_when_nearly_equal_or_opposite() -> void:
	var a := Vector3(-1, 0, 0)
	var b := Vector3(-1, 0.0004, 0.0003).normalized()
	assert_almost_eq(DragonClimb.ease_toward(a, b, 0.5).length(), 1.0, 0.0001)
	var flip := DragonClimb.ease_toward(Vector3.UP, Vector3.DOWN, 0.5)
	assert_almost_eq(flip.length(), 1.0, 0.0001)
	assert_almost_eq(flip.dot(Vector3.UP), 0.0, 0.01, "half way over")
	var mid := DragonClimb.ease_toward(Vector3.DOWN, WALL, 0.5)
	assert_almost_eq(mid.angle_to(Vector3.DOWN), PI * 0.25, 0.001)

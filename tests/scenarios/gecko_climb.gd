extends Scenario
## Gecko climbing (docs/design/gecko_climb.md) on the flat test level: the
## dragon climbs the back wall under the roof, goes round the inside corner
## onto the roof's underside and hangs there upside down, crawls along it
## steered by the look, then flap drops it to the ground. On the long wall,
## looking along it, W crawls sideways and the body turns to face that way.
## Then the same through the player's camera, which rolls with the dragon.
## Hanging still it rests, Z sleeps (time ×8), a hit or Z wakes it.
## Screenshots: `wall_turned`, `corner`, `roof_<n>`, `roof_side`, `asleep`, `cam_*`.
const TAGS := ["smoke"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const START_STAGE := &"adult"


func timeout_seconds() -> float:
	return 120.0


var _d: Dragon


func run() -> void:
	_d = dragon()
	check(world().shape is TestLevelShape, "The world is the test level")
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	var cap := _d._capsule()

	# --- The long wall: the look steers sideways, the body turns ------------
	var wall := TestLevelShape.place_of("wall")
	_d.teleport(Vector3(0.0, TestLevelShape.GROUND + 0.5, wall.z + 3.0 + cap.x + 1.0), 0.0)
	check(await wait_for_landing(10.0), "At the long wall's foot")
	check(await _climb_on(0.0), "Walking into the wall it grabs on")
	await _hold(Vector2(0.0, 1.0), 0.0, 1.0)
	var start := _d.global_position
	await _hold(Vector2(0.0, 1.0), -PI * 0.5 + 0.25, 2.0)  # look east along it
	var moved := _d.global_position - start
	check(_d.motion.mode == DragonMode.CLING and moved.x > 3.0,
			"Looking along the wall, W crawls along it (%.1f m east)" % moved.x)
	check(_d.motion.climb_heading.x > 0.8, "The body turned to face along the wall (%s)" % _d.motion.climb_heading)
	await _shot("wall_turned", Vector3(-3.0, -1.0, 8.0))
	_d.input.move = Vector2.ZERO
	_d.input.descend = true
	await wait_physics_frames(2)
	_d.input.descend = false
	await wait_for_landing(10.0)

	# --- Up the back wall and onto the roof's underside --------------------
	var back := TestLevelShape.place_of("roof_wall")
	var face_z := back.z - 1.5  # its north face, under the roof
	var roof_y := TestLevelShape.GROUND + 8.0
	_d.teleport(Vector3(0.0, TestLevelShape.GROUND + 0.5, face_z - cap.x - 1.0), PI)
	check(await wait_for_landing(10.0), "At the back wall's foot, under the roof")
	_d.vitals.reset()  # rested for the climb
	check(await _climb_on(PI), "It grabs the back wall")
	var t := 0.0
	while t < 8.0 and not _under_roof():
		# Looking up the wall (as the camera will, rolling with the body).
		await _hold(Vector2(0.0, 1.0), PI, 0.1, 1.0)
		t += 0.1
	note("corner_seconds", t)
	await _shot("corner", Vector3(8.0, -2.0, -6.0))
	check(_under_roof(), "It climbs round the inside corner onto the roof (normal %s)" % _d.motion.climb_normal)
	start = _d.global_position
	for i in 4:
		await _hold(Vector2(0.0, 1.0), 0.0, 0.6)  # look north, along the roof
		await _shot("roof_%d" % i, Vector3(7.0, -5.0, 4.0))
		note("roof_%d" % i, {"pos": _d.global_position, "normal": _d.motion.climb_normal, "heading": _d.motion.climb_heading, "gap": _d.motion.surface.get("gap", -1.0)})
	moved = _d.global_position - start
	check(_d.motion.mode == DragonMode.CLING and _under_roof(), "It hangs under the roof while it crawls")
	check(moved.z < -2.0, "Looking north it crawls north along the roof (%.1f m)" % -moved.z)
	var gap := float(_d.motion.surface.get("gap", INF))
	check(gap < 0.4, "Its back is held at the roof (%.2f m off it)" % gap)
	note("roof_y", roof_y)
	_d.input.move = Vector2.ZERO
	await wait_seconds(1.0)
	var y := _d.global_position.y
	await wait_seconds(1.0)
	check(_d.motion.mode == DragonMode.CLING and absf(_d.global_position.y - y) < 0.05,
			"Still, it hangs there with no gravity")
	await _shot("roof_side", Vector3(9.0, -3.0, 0.0))
	await _rest_and_sleep()

	# --- Flap lets go, down off the roof -----------------------------------
	_d.input.flap = true
	await wait_physics_frames(2)
	_d.input.flap = false
	await wait_physics_frames(6)
	check(_d.motion.mode != DragonMode.CLING and _d.motion.velocity.y < 0.0, "Flap drops it down off the roof")
	check(await wait_for_landing(10.0), "It lands under the roof")

	# --- Again through the player's camera, which rolls with the dragon ------
	await _by_camera(face_z, cap)
	var player: NetPlayer = main().session.players[multiplayer.get_unique_id()]
	check(player.rejected_moves == 0, "The move check refuses nothing (%d)" % player.rejected_moves)


## Up the back wall with W held and the player's camera left at rest behind
## (the look sent as the player controller sends it): the view rolls onto the
## wall and then upside down under the roof, which carries the look round the
## corner with no turn of the mouse. Screenshots `cam_wall`, `cam_roof`,
## `cam_roof_fp` (first person), `cam_down`.
func _by_camera(face_z: float, cap: Vector2) -> void:
	_d = dragon()
	_d.teleport(Vector3(0.0, TestLevelShape.GROUND + 0.5, face_z - cap.x - 1.0), PI)
	check(await wait_for_landing(10.0), "Back at the back wall's foot")
	_d.vitals.reset()
	var cam: DragonCamera = main().dragon_camera
	cam.look_from_behind(PI)
	var t := 0.0
	var shot_wall := false
	while t < 8.0 and not _under_roof():
		await _drive(cam, Vector2(0.0, 1.0), 0.1)
		t += 0.1
		if not shot_wall and _d.motion.mode == DragonMode.CLING and t > 1.2:
			shot_wall = true
			check(cam.frame.up().z < -0.3, "On the wall the view has rolled toward it (up %s)" % cam.frame.up())
			await _cam_shot("cam_wall")
	note("cam_corner_seconds", t)
	check(_under_roof(), "W alone, the rolling view takes it round the corner onto the roof")
	await _drive(cam, Vector2(0.0, 1.0), 1.5)
	check(_under_roof(), "It crawls on under the roof")
	await _drive(cam, Vector2.ZERO, 1.0)
	check(cam.frame.up().y < -0.9, "The view is upside down under the roof (up %s)" % cam.frame.up())
	var look := CameraFrame.dir(_d.input.look_yaw, _d.input.look_pitch + DragonCamera.REST_PITCH)
	check(look.distance_to(cam.frame.world_dir(cam.yaw, cam.pitch)) < 0.01, "The look sent is the view's world look")
	await _cam_shot("cam_roof")
	cam.first_person = true
	await _drive(cam, Vector2.ZERO, 0.5)
	check(cam.is_first_person() and cam.global_basis.y.y < -0.5, "First person rolls upside down too")
	await _cam_shot("cam_roof_fp")
	cam.first_person = false
	await _over_the_edge(cam)
	_d.input.flap = true
	await wait_physics_frames(2)
	_d.input.flap = false
	check(await wait_for_landing(10.0), "Flap drops it to the ground")
	await _drive(cam, Vector2.ZERO, 3.0)
	check(cam.frame.is_level(), "On the ground the view is level again")
	await _cam_shot("cam_down")


## Owner play-test 2026-12-28: crawling upside down off the roof's edge the
## dragon shook (the held normal flicked between the roof and its side face
## every tick, the heading went to zero) and the view shook with it. Now it
## goes round the edge smoothly: the normal never jumps or zigzags, the
## heading carries round (north under the roof, up the face). Screenshot
## `edge`.
func _over_the_edge(cam: DragonCamera) -> void:
	var edge_z := TestLevelShape.place_of("roof").z - 10.0  # the roof's north edge
	var normals: Array[Vector3] = []
	var zero_heading := 0
	var t := 0.0
	var shot := false
	while t < 6.0 and _d.motion.mode == DragonMode.CLING and _d.motion.climb_normal.y < 0.5:
		await _drive(cam, Vector2(0.0, 1.0), 1.0 / 60.0)
		t += 1.0 / 60.0
		if _d.global_position.z < edge_z + 1.5:
			normals.append(_d.motion.climb_normal)
			if _d.motion.climb_heading == Vector3.ZERO:
				zero_heading += 1
			if not shot and _d.motion.climb_normal.y > -0.8 and _d.motion.climb_normal.y < -0.2:
				shot = true
				await _cam_shot("edge")
	var biggest := 0.0
	var zigzag := 0
	var back := 0.0
	for i in range(1, normals.size()):
		biggest = maxf(biggest, normals[i - 1].angle_to(normals[i]))
		if i >= 2 and (normals[i] - normals[i - 1]).dot(normals[i - 1] - normals[i - 2]) < -0.0005:
			zigzag += 1
			back = maxf(back, normals[i - 1].angle_to(normals[i]))
	note("edge", {"ticks": normals.size(), "biggest_step": biggest, "zigzags": zigzag, "biggest_zigzag": back, "zero_heading": zero_heading, "end_normal": _d.motion.climb_normal})
	check(normals.size() > 5, "It reached the roof's edge (%d ticks there)" % normals.size())
	check(_d.motion.mode == DragonMode.CLING, "It holds on round the roof's edge")
	check(_d.motion.climb_normal.y > -0.3, "It went round onto the side face or over the top (normal %s)" % _d.motion.climb_normal)
	check(biggest <= DragonClimb.EDGE_TURN / 60.0 + 0.01, "The held normal never jumps (biggest step %.2f rad)" % biggest)
	check(zigzag <= 10 and back < 0.15, "It does not shake round the edge (before: 1.57 rad flips every tick) (%d small turns back, the biggest %.3f rad)" % [zigzag, back])
	check(zero_heading == 0, "The heading carries round the edge (%d ticks without one)" % zero_heading)


## Holds `move` for `seconds`, sending the camera's look as the player
## controller does.
func _drive(cam: DragonCamera, move: Vector2, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		var look := cam.look_angles()
		_d.input.move = move
		_d.input.look_yaw = look.x
		_d.input.look_pitch = look.y
		_d.input.first_person = cam.is_first_person()
		await wait_physics_frames(1)
		t += get_physics_process_delta_time()


func _cam_shot(label: String) -> void:
	if not is_headless():
		await screenshot(label)


## Hanging still under the roof: it rests and gets stamina back; Z sleeps
## (time ×8), a hit wakes it (×1); Z sleeps again and Z wakes it.
## Screenshot `asleep`.
func _rest_and_sleep() -> void:
	var clock := world().clock
	_d.input.move = Vector2.ZERO
	_d.vitals.stamina.value = _d.vitals.stamina.max_value * 0.3
	await wait_seconds(1.5)
	check(_d.is_resting(), "Hanging still a moment, it rests")
	check(Hud.sleep_line(main().session).begins_with("Resting"), "The HUD offers sleep (%s)" % Hud.sleep_line(main().session))
	var before := _d.vitals.stamina.value
	await wait_seconds(2.0)
	check(_d.vitals.stamina.value > before + 1.0, "Resting, stamina comes back (%.1f -> %.1f)" % [before, _d.vitals.stamina.value])
	await _press_tail()
	check(_d.is_asleep(), "Z while resting: asleep")
	check(_d.tail_anim <= 0.0, "...not a tail sweep")
	await wait_physics_frames(3)
	check(is_equal_approx(clock.speed, SleepTime.SPEED), "Asleep alone: time runs x8 (x%.0f)" % clock.speed)
	note("sleep_line", Hud.sleep_line(main().session))
	var y := _d.global_position.y
	_d.input.move = Vector2(0.0, 1.0)
	await wait_seconds(0.5)
	check(absf(_d.global_position.y - y) < 0.05 and _d.global_position.distance_to(Vector3(_d.global_position.x, y, _d.global_position.z)) < 0.05,
			"Asleep, the move keys do nothing")
	_d.input.move = Vector2.ZERO
	await _shot("asleep", Vector3(6.0, -3.0, 3.0))
	_d.vitals.damage(1.0, main().session.settings.effective())
	await wait_physics_frames(3)
	check(not _d.is_asleep() and is_equal_approx(clock.speed, 1.0), "A hit wakes it and time runs x1 again")
	await wait_seconds(1.2)
	await _press_tail()
	check(_d.is_asleep(), "Asleep again")
	await wait_seconds(0.5)
	await _press_tail()
	check(not _d.is_asleep(), "Z wakes it")
	await wait_physics_frames(3)
	check(is_equal_approx(clock.speed, 1.0), "Awake: time x1")
	check(_d.motion.mode == DragonMode.CLING, "Still on the roof after all that")


func _press_tail() -> void:
	_d.input.tail = true
	await wait_physics_frames(3)
	_d.input.tail = false
	await wait_physics_frames(2)


func _under_roof() -> bool:
	return _d.motion.mode == DragonMode.CLING and _d.motion.climb_normal.y < -0.8


## Walks forward facing `yaw` until it grabs on.
func _climb_on(yaw: float) -> bool:
	var t := 0.0
	while t < 5.0:
		_d.input.look_yaw = yaw
		_d.input.move = Vector2(0.0, 1.0)
		if _d.motion.mode == DragonMode.CLING:
			return true
		await wait_seconds(0.05)
		t += 0.05
	return _d.motion.mode == DragonMode.CLING


func _hold(move: Vector2, look_yaw: float, seconds: float, look_pitch: float = 0.0) -> void:
	var t := 0.0
	while t < seconds:
		_d.input.move = move
		_d.input.look_yaw = look_yaw
		_d.input.look_pitch = look_pitch
		await wait_physics_frames(1)
		t += get_physics_process_delta_time()


## A screenshot from `offset` off the dragon, looking at it (on a display).
func _shot(label: String, offset: Vector3) -> void:
	if is_headless():
		return
	var keep := _d.input.move
	var yaw := _d.input.look_yaw
	var cam := camera()
	cam.global_position = _d.global_position + offset
	cam.look_at(_d.global_position + Vector3.UP * 1.5)
	await screenshot(label)
	_d = dragon()
	_d.input.move = keep
	_d.input.look_yaw = yaw

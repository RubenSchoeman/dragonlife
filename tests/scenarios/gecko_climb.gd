extends Scenario
## Gecko climbing (docs/design/gecko_climb.md) on the flat test level: the
## dragon climbs the back wall under the roof, goes round the inside corner
## onto the roof's underside and hangs there upside down, crawls along it
## steered by the look, then flap drops it to the ground. On the long wall,
## looking along it, W crawls sideways and the body turns to face that way.
## Screenshots: `wall_turned`, `corner`, `roof_<n>`, `roof_side`.

const TEST_LEVEL := true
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

	# --- Flap lets go, down off the roof -----------------------------------
	_d.input.flap = true
	await wait_physics_frames(2)
	_d.input.flap = false
	await wait_physics_frames(6)
	check(_d.motion.mode != DragonMode.CLING and _d.motion.velocity.y < 0.0, "Flap drops it down off the roof")
	check(await wait_for_landing(10.0), "It lands under the roof")
	var player: NetPlayer = main().session.players[multiplayer.get_unique_id()]
	check(player.rejected_moves == 0, "The move check refuses nothing (%d)" % player.rejected_moves)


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

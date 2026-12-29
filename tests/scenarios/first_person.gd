extends Scenario
## First-person view (owner request 2026-11-24): zooming in all the way puts
## the camera on the dragon's head; it looks only as far as the head turns;
## gliding without W it looks round without steering; zooming out leaves it.
## Drives the real camera and controller through input actions.
const TAGS := ["smoke", "visual"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var d := dragon()
	var cam := main().dragon_camera
	main().controller.enabled = true
	DebugConsole.execute("time 10")
	check(await wait_for_landing(), "The dragon should land on its feet after spawning")
	await wait_physics_frames(20)
	var heading := d.motion.yaw
	cam.look_from_behind(heading)

	# Zoom in all the way; one more step goes first person.
	cam.distance = cam.min_distance * 1.1
	_zoom("zoom_in")
	check(not cam.is_first_person(), "Zooming in to the closest orbit is still third person")
	_zoom("zoom_in")
	check(cam.is_first_person(), "One more step in should go first person")
	await wait_frames(3)
	if d.model != null:
		var eye := d.model.eye_position()
		note("eye_offset_m", cam.global_position.distance_to(eye))
		check(cam.global_position.distance_to(eye) < 0.3, "The camera should sit on the head (%.2f m off)" % cam.global_position.distance_to(eye))
	check(cam.global_position.y > d.global_position.y + 1.5, "The head's eye should be well above the feet")
	var forward := -cam.global_basis.z
	check(absf(angle_difference(atan2(-forward.x, -forward.z), heading)) < 0.05, "It should look where the dragon faces")
	await screenshot("standing")

	# Looking round standing still: no further than the head turns.
	cam.yaw = wrapf(heading + 2.3, -PI, PI)
	await wait_frames(3)
	await wait_physics_frames(2)
	note("look_left", angle_difference(heading, cam.yaw))
	check(absf(angle_difference(heading, cam.yaw) - DragonAnimator.LOOK_YAW_MAX) < 0.05, "The look should stop where the head stops")
	check(absf(angle_difference(heading, d.input.look_yaw) - DragonAnimator.LOOK_YAW_MAX) < 0.05, "The dragon should be told the held look")
	check(absf(angle_difference(heading, d.motion.yaw)) < 0.05, "Looking round should not turn the body")
	await wait_frames(20)
	await screenshot("look_left")
	cam.yaw = heading
	cam.pitch = DragonCamera.PITCH_MIN
	await wait_frames(20)
	await screenshot("look_down")
	cam.pitch = DragonCamera.REST_PITCH

	# Backing up (S): the dragon turns round and walks; the view stays with
	# the head and the look does not chase the body round.
	cam.yaw = heading
	await wait_physics_frames(2)
	Input.action_press("move_back")
	await wait_physics_frames(150)
	var turned := absf(angle_difference(heading, d.motion.yaw))
	note("backing_turn", turned)
	check(turned > PI - 0.3, "S should turn the dragon round (turned %.2f rad)" % turned)
	check(absf(angle_difference(heading, cam.yaw)) < 0.05, "The look should stay put while backing")
	Input.action_release("move_back")
	await wait_physics_frames(5)
	var facing := d.motion.yaw
	check(absf(angle_difference(facing, cam.yaw)) < DragonAnimator.LOOK_YAW_MAX + 0.01, "Let go, the look comes back to what the head shows")
	await wait_physics_frames(30)
	check(absf(angle_difference(facing, d.motion.yaw)) < 0.05, "Standing again, the body should hold still")

	# Fly up, then glide without W: looking round does not steer. High
	# enough that the glide and the W turn after it stay over the blocks
	# (flown into one with W held it would grab on: climbing.md).
	Input.action_press("flap")
	await wait_physics_frames(420)
	Input.action_release("flap")
	check(d.motion.mode == DragonMode.AIR, "Flapping should take off in first person")
	await wait_physics_frames(60)
	var glide_heading := d.motion.yaw
	cam.yaw = wrapf(glide_heading - 1.2, -PI, PI)
	await wait_physics_frames(90)
	check(absf(angle_difference(glide_heading, d.motion.yaw)) < 0.05, "Gliding without W, looking round should not turn the dragon")
	check(absf(angle_difference(glide_heading, cam.yaw) + 1.2) < 0.05, "The view should look where the mouse turned it")
	await screenshot("glide_look")

	# W: it flies where the view looks.
	Input.action_press("move_forward")
	await wait_physics_frames(150)
	Input.action_release("move_forward")
	note("w_turn_left_over", angle_difference(d.motion.yaw, cam.yaw))
	check(d.motion.mode == DragonMode.AIR, "Still flying after the W turn (%s)" % DragonMode.NAMES[d.motion.mode])
	check(absf(angle_difference(d.motion.yaw, cam.yaw)) < 0.15, "W should fly where the first-person view looks")

	# Zoom out: back to the orbit behind the dragon.
	_zoom("zoom_out")
	await wait_frames(3)
	check(not cam.is_first_person(), "Zooming out should leave first person")
	var pivot := d.global_position + Vector3.UP * cam.height * clampf(d.size(), 0.2, 1.0)
	check(cam.global_position.distance_to(pivot) > 2.0, "The camera should be back behind the dragon")
	await screenshot("third_person")


func _zoom(action: StringName) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	main().dragon_camera._unhandled_input(e)

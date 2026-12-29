extends Scenario
## Phase 2: walking and looking. A scripted dragon spawns, lands on its feet,
## looks around with its head only, walks and runs where it is told relative
## to the look direction, and stays on the ground.
const TAGS := ["smoke"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var d := dragon()
	var w := world()
	check(main().dragon_camera.current, "The dragon camera should be the active camera")
	check(await wait_for_landing(), "The dragon should land on its feet after spawning")
	await wait_physics_frames(30)
	var start := d.global_position
	var ground := w.loaded_ground_height(start.x, start.z)
	check(absf(start.y - ground) < 0.3, "The dragon should stand on the ground (dragon %.2f, ground %.2f)" % [start.y, ground])
	check(d.motion.horizontal_speed() < 0.05, "The dragon should stand still without input")
	note("spawn", [start.x, start.y, start.z])
	note("spawn_formula_height", w.shape.height_at(start.x, start.z))

	# Standing still: looking around turns the head, not the body.
	var heading := d.motion.yaw
	d.input.look_yaw = heading + 1.1
	d.input.look_pitch = 0.3
	await wait_seconds(1.5)
	check(d.motion.yaw == heading and d.global_position.distance_to(start) < 0.05, "Looking around should not turn or move the body")
	check(absf(d.look_relative().x - 1.1) < 0.001, "The head should be asked to look 1.1 rad left (got %.2f)" % d.look_relative().x)
	if d.model != null:
		var skeleton := d.model.skeleton
		var head := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("head"))
		var facing := -head.basis.z
		var wanted := Basis.from_euler(Vector3(0.3, heading + 1.1, 0.0)) * Vector3.FORWARD
		note("head_off_target_rad", facing.angle_to(wanted))
		check(facing.angle_to(wanted) < 0.25, "The head should face the look direction (off by %.2f rad)" % facing.angle_to(wanted))
		await screenshot("look")
	d.input.look_pitch = 0.0

	# Walk the way the dragon already faces.
	d.input.look_yaw = heading
	d.input.move = Vector2(0.0, 1.0)
	await wait_physics_frames(180)
	var walked := d.global_position - start
	var flat := Vector3(walked.x, 0.0, walked.z)
	note("walked_m", flat.length())
	check(flat.length() > d.def.walk_speed * 3.0 * 0.6, "3 s of walking should cover most of %.0f m (got %.1f)" % [d.def.walk_speed * 3.0, flat.length()])
	check(flat.normalized().dot(Vector3(-sin(heading), 0.0, -cos(heading))) > 0.9, "It should walk the way it was told")
	check(d.motion.mode == DragonMode.GROUND, "Walking should stay in ground mode")
	var here := d.global_position
	check(absf(here.y - w.loaded_ground_height(here.x, here.z)) < 0.6, "It should follow the ground while walking")

	# Run to the left of the look direction: the body turns a quarter circle.
	d.input.move = Vector2(-1.0, 0.0)
	d.input.sprint = true
	await wait_physics_frames(120)
	check(absf(angle_difference(d.motion.yaw, heading + PI * 0.5)) < 0.1, "The body should turn to face left of the camera")
	check(absf(angle_difference(d.rotation.y, d.motion.yaw)) < 0.001, "The node should face the motion heading")
	note("run_speed", d.motion.horizontal_speed())
	check(d.motion.horizontal_speed() > d.def.walk_speed, "Sprinting should be faster than walking (got %.1f)" % d.motion.horizontal_speed())

	d.input.clear()
	await wait_physics_frames(60)
	check(d.motion.horizontal_speed() < 0.1, "It should stop when the keys are released")
	check(DebugConsole.execute("dragon").contains("mode ground"), "`dragon` should report ground mode")

	# Teleporting keeps it safe until the new ground has loaded.
	var far := w.shape.find_land(Vector2(here.x + 1500.0, here.z + 1500.0))
	DebugConsole.execute("tp %f %f" % [far.x, far.y])
	check(d.global_position.distance_to(here) > 1000.0, "`tp` should move the dragon")
	check(not d.is_grounded(), "It should not count as standing right after a teleport")
	check(await wait_for_landing(60.0), "The dragon should come down safely after a teleport")
	here = d.global_position
	check(absf(here.y - w.loaded_ground_height(here.x, here.z)) < 0.6, "It should stand on the new ground")

	if not is_headless():
		check(d.model != null, "A drawn dragon should have a model")
		main().dragon_camera.look_from_behind(d.motion.yaw + 0.6)
		await wait_seconds(4.0)
		await screenshot("stand")
		d.input.look_yaw = d.motion.yaw
		d.input.move = Vector2(0.0, 1.0)
		await wait_seconds(1.5)
		await screenshot("walk")

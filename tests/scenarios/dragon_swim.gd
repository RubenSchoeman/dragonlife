extends Scenario
## Phase 2: swimming. A scripted dragon drops into the sea, floats, swims,
## goes under and comes back up, takes off from the water, and walks out of
## the shallows onto the shore. On the test level's pool.
const TAGS := []

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 170.0


func run() -> void:
	var d := dragon()
	var w := world()
	var shape := w.shape
	DebugConsole.execute("time 10")
	check(await wait_for_landing(), "The dragon should land on its feet after spawning")
	var start := d.global_position
	# The test level's pool: toward its middle from the spawn, a deep spot
	# short of the middle, the deep edge and the dry shore behind it.
	var middle := TestLevelShape.POOL_CENTRE
	var seaward := (middle - Vector2(start.x, start.z)).normalized()
	var deep := middle - seaward * 15.0
	var spot := middle - seaward * 22.0
	var land := middle - seaward * 50.0
	check(shape.water_depth_at(deep.x, deep.y) > 6.0, "The test spot should be deep water")
	var float_y := TerrainShape.SEA_LEVEL - d.def.float_depth

	# Drop in from 8 m, braking so it comes down steeply (from the 30 m of
	# `tp` it would glide past the pool).
	main().session.teleport_local(Vector3(deep.x, TerrainShape.SEA_LEVEL + 8.0, deep.y))
	d.input.look_yaw = atan2(-seaward.x, -seaward.y)
	main().dragon_camera.yaw = d.input.look_yaw
	d.motion.yaw = d.input.look_yaw
	d.input.move = Vector2(0.0, -1.0)
	var swimming := false
	for i in 60 * 40:
		await get_tree().physics_frame
		if d.motion.mode == DragonMode.SWIM:
			swimming = true
			break
	d.input.clear()
	check(swimming, "The dragon should start swimming when it comes down on deep water")
	await wait_physics_frames(300)
	note("float_y", d.global_position.y)
	check(d.motion.mode == DragonMode.SWIM, "It should keep swimming")
	check(absf(d.global_position.y - float_y) < 0.2, "It should float with its feet %.1f m under water (got %.2f)" % [d.def.float_depth, d.global_position.y])
	check(d.submersion() > 0.0, "It should know it is in water")
	check(DebugConsole.execute("dragon").contains("mode swim"), "`dragon` should report swim mode")

	# Swim forward.
	var from := d.global_position
	# Across the pool, through its deep middle.
	var across := Vector2(middle.x - from.x, middle.y - from.z).normalized()
	d.motion.yaw = atan2(-across.x, -across.y)
	d.input.look_yaw = d.motion.yaw
	main().dragon_camera.yaw = d.motion.yaw
	d.input.move = Vector2(0.0, 1.0)
	await wait_physics_frames(240)
	var swum := Vector2(d.global_position.x - from.x, d.global_position.z - from.z).length()
	note("swum_4s_m", swum)
	check(swum > d.def.swim_speed * 4.0 * 0.75, "4 s of swimming should cover most of %.0f m (got %.1f)" % [d.def.swim_speed * 4.0, swum])
	check(absf(d.global_position.y - float_y) < 0.3, "It should stay at the surface while swimming")
	d.input.clear()

	# Under and back up.
	d.input.descend = true
	await wait_physics_frames(120)
	note("dive_y", d.global_position.y)
	check(d.global_position.y < float_y - 3.0, "Descend should swim down (y %.1f)" % d.global_position.y)
	d.input.descend = false
	await wait_physics_frames(300)
	check(absf(d.global_position.y - float_y) < 0.3, "It should float back up to the surface (y %.2f)" % d.global_position.y)

	# Take off from the water.
	d.input.flap = true
	await wait_physics_frames(120)
	check(d.motion.mode == DragonMode.AIR, "Flap at the surface should take off")
	check(d.global_position.y > 5.0, "It should climb out of the water (y %.1f)" % d.global_position.y)
	d.input.clear()

	# Swim from the shallows onto the shore.
	var shallow := spot
	for i in 400:
		shallow = spot.lerp(land, i / 400.0)
		if shape.water_depth_at(shallow.x, shallow.y) < 3.0:
			break
	note("shallow_depth", shape.water_depth_at(shallow.x, shallow.y))
	var ashore := atan2(seaward.x, seaward.y)
	d.teleport(Vector3(shallow.x, float_y, shallow.y), ashore)
	d.input.look_yaw = ashore
	main().dragon_camera.yaw = ashore
	d.input.move = Vector2(0.0, 1.0)
	var walking := false
	for i in 60 * 40:
		await get_tree().physics_frame
		if d.motion.mode == DragonMode.GROUND and d.is_on_floor():
			walking = true
			break
	check(walking, "Swimming into the shallows should end in walking")
	var dry := false
	for i in 60 * 30:
		await get_tree().physics_frame
		if d.global_position.y > TerrainShape.SEA_LEVEL + 0.3:
			dry = true
			break
	d.input.clear()
	check(dry, "It should walk out of the water onto dry land (y %.2f)" % d.global_position.y)
	check(d.motion.mode == DragonMode.GROUND, "It should be in ground mode on the shore")
	await wait_physics_frames(30)

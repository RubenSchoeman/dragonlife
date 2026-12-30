extends Scenario
## Phase 6: animals appear by themselves round the player (never right next
## to it), are drawn, and go when the player leaves; killed ones are missed.
const TAGS := ["world"]
## tools/check.sh runs it on its own: its tick-time limit means nothing beside other games.
const ALONE := true


func wants_fauna() -> bool:
	return true


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var fauna := session.fauna
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	await wait_seconds(2.0)
	var here := d.global_position
	var n := fauna.sim.creatures.size()
	note("census_start", DebugConsole.execute("fauna"))
	check(n > 5, "Animals should appear round the player (%d)" % n)
	var too_close := 0
	var too_far := 0
	for c: Creature in fauna.sim.creatures.values():
		var flat := Vector2(c.position.x - here.x, c.position.z - here.z).length()
		if flat < FaunaSpawner.MIN_PLAYER_DISTANCE - c.def.group_radius:
			too_close += 1
		if flat > FaunaSpawner.SPAWN_RADIUS + FaunaSpawner.CELL * 1.5:
			too_far += 1
	check(too_close == 0, "No animal should appear right next to the player (%d did)" % too_close)
	check(too_far == 0, "Animals appear only round the player (%d far away)" % too_far)
	if world().fauna_layer != null:
		check(world().fauna_layer.views.size() > 0, "Animals near the camera are drawn")

	# Frame time with animals about.
	var worst := 0.0
	var t_end := Time.get_ticks_msec() + 3000
	var last := Time.get_ticks_usec()
	while Time.get_ticks_msec() < t_end:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
	note("worst_frame_ms", worst)
	note("animals", fauna.sim.creatures.size())
	note("fauna_max_tick_ms", fauna.max_tick_usec / 1000.0)
	fauna.max_tick_usec = 0
	await wait_seconds(2.0)
	note("fauna_max_tick_ms_steady", fauna.max_tick_usec / 1000.0)
	check(fauna.max_tick_usec < 4000, "Running the animals should take under 4 ms a tick (%.2f)" % (fauna.max_tick_usec / 1000.0))

	# Far away: the old animals go, new ones come.
	var old_ids := fauna.sim.creatures.keys()
	var far := here + Vector3(3000.0, 0.0, 0.0)
	var land := world().shape.find_land(Vector2(far.x, far.z))
	session.teleport_local(Vector3(land.x, world().shape.height_at(land.x, land.y) + 2.0, land.y))
	await wait_seconds(3.0)
	var stayed := 0
	for id: int in old_ids:
		if fauna.sim.creatures.has(id):
			stayed += 1
	check(stayed == 0, "Animals round the old place should be gone (%d stayed)" % stayed)
	note("census_far", DebugConsole.execute("fauna"))
	check(fauna.spawner.active.size() > 0, "Cells round the new place are active")

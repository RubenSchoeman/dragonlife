extends AbilityScenario
## Hiding in the forest fog (docs/design/forest_fog.md), on the test level
## with the fog laid everywhere: a deer that runs from the dragon at 25 m,
## and a wild dragon that warns it at 30 m, take no notice of it in the fog;
## a gust that blows the fog off it shows it again; right by it they see it.
## Also notes what the hiding costs the server.
const TEST_LEVEL := true
const FAST := true


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var d := dragon()
	var s := session()
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	DebugConsole.execute("time 23")
	DebugConsole.execute("weather clear now")
	DebugConsole.execute("fog everywhere")

	# A deer, 25 m off.
	var def := fauna_def(&"deer")
	note("deer_flee_distance", def.flee_distance)
	check(def.flee_distance > 25.0, "A deer runs from a dragon at 25 m")
	var deer := s.fauna.spawn(def, 1.0, ahead(25.0))
	var fled := func() -> bool: return deer.state == Creature.State.FLEE
	check(not await _until(fled, 1.5), "In the fog it does not see the dragon")
	check(DebugConsole.execute("fog").contains("see you from 20 m"), "`fog` says so (%s)" % DebugConsole.execute("fog"))
	DebugConsole.execute("gust")
	check(await _until(fled, 2.0), "A gust blows the fog off the dragon: the deer runs")
	s.fauna.sim.creatures.erase(deer.id)
	await wait_seconds(FogRules.gust_seconds() + 1.0)
	var near := s.fauna.spawn(def, 1.0, ahead(12.0))
	check(await _until(func() -> bool: return near.state == Creature.State.FLEE, 2.0), "A deer 12 m off sees it in the fog")
	s.fauna.sim.creatures.erase(near.id)

	# A wild dragon at its lair, 30 m off.
	var w := s.wild.spawn_at(DragonDef.load_by_id(&"earth"), GrowthRules.adult(GrowthRules.stages()), ahead(30.0))
	var warns := func() -> bool: return w.brain.state == WildBrain.State.WARN or w.brain.state == WildBrain.State.ATTACK
	check(not await _until(warns, 3.0), "A wild dragon 30 m off does not see it in the fog (%s)" % w.brain.state_name())
	DebugConsole.execute("fog 0")
	check(await _until(warns, 3.0), "Without the fog it warns it (%s)" % w.brain.state_name())
	DebugConsole.execute("fog 1")
	s.teleport_local(d.global_position - d.motion.forward() * 40.0)
	check(await _until(func() -> bool: return w.foe_id == 0, 20.0), "Going off into the fog shakes it off (%s)" % w.brain.state_name())

	# What one look costs (a body is looked at 4 times a second).
	DebugConsole.execute("fog auto")
	DebugConsole.execute("time 23")
	var fog := world().fog
	fog.set_forced(1.0, false)
	var t := Time.get_ticks_usec()
	for i in 1000:
		fog.thickness_at(d.global_position)
	note("look_usec", (Time.get_ticks_usec() - t) / 1000.0)
	DebugConsole.execute("fog auto")


func _until(done: Callable, seconds: float) -> bool:
	var end := game_seconds() + seconds
	while game_seconds() < end:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()

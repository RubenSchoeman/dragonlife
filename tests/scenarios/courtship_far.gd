extends Scenario
## A mating call from far off, as in play (owner play-test 2026-12-30: "It is
## impossible to get close enough to actually use the mating call"): a wild
## adult rests 185 m away and has not noticed the player. R with the aim
## dot on it and then T opens the menu, the call reaches it, it comes to the player and
## watches it, without a warning or an attack. A second one, whose warning ran
## out, is calmed by a call. See docs/design/nesting.md, "Heard from far off".
const TAGS := []

const TEST_LEVEL := true
const FAST := true
const DRAGON_TYPE := &"fire"

const FAR := 185.0


func timeout_seconds() -> float:
	return 180.0


func run() -> void:
	var d := dragon()
	var s := main().session
	var t := s.targeting
	check(await wait_for_landing(60.0), "The dragon lands")
	DebugConsole.execute("grow adult")
	await wait_seconds(0.5)
	s.fauna.paused = true
	var fwd := -d.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var adult := GrowthRules.adult(GrowthRules.stages())
	var w := s.wild.spawn_at(DragonDef.load_by_id(&"water"), adult, d.global_position + fwd * FAR)
	_quiet(w.brain)
	await wait_seconds(1.0)
	var dist := d.global_position.distance_to(w.dragon.global_position)
	note("distance", dist)
	check(dist > AggressionRules.SIGHT + 20.0 and w.brain.state == WildBrain.State.REST, "It rests %.0f m off, unaware (%s)" % [dist, w.brain.state_name()])

	await _call(w)
	check(w.brain.state == WildBrain.State.COURTED and w.brain.interest > 0.0, "It hears the call (%s; %s)" % [w.brain.state_name(), s.emotes.last_refusal])
	var said := "\n".join(s.nesting.current_message())
	check(said.contains("comes to you"), "The player is told (%s)" % said)
	var t0 := game_msec()
	var near := func() -> bool: return w.pilot.on_ground() and d.global_position.distance_to(w.dragon.global_position) < WildBrain.WARN_DISTANCE + 3.0
	check(await _until(near, 40.0), "It comes to the player (%.0f m)" % d.global_position.distance_to(w.dragon.global_position))
	note("came_seconds", (game_msec() - t0) / 1000.0)
	await wait_seconds(w.brain.warn_seconds + 3.0)
	check(w.brain.state == WildBrain.State.COURTED and w.brain.warnings + w.brain.attacks == 0, "and stays, without a warning or an attack (%s)" % w.brain.state_name())
	check(d.vitals.health.value >= d.vitals.health.max_value - 0.01, "The player is unhurt")
	s.wild.clear()

	# The warning ran out: a call still calms it.
	var w2 := s.wild.spawn_at(DragonDef.load_by_id(&"earth"), adult, d.global_position + fwd * 100.0)
	_quiet(w2.brain)
	check(await _until(func() -> bool: return w2.brain.state == WildBrain.State.ATTACK, 20.0), "Another one attacks after its warning (%s)" % w2.brain.state_name())
	await _call(w2)
	check(w2.brain.state == WildBrain.State.COURTED, "A call calms it (%s)" % w2.brain.state_name())
	s.fauna.paused = false
	s.wild.clear()


## R with the aim dot on it, T, mouse up, the bite button.
func _call(w: WildDragon) -> void:
	var d := dragon()
	var t := main().session.targeting
	aim_dot_at(Targeting.body_centre(w.dragon))
	await wait_physics_frames(2)
	if t.id != w.dragon.net_id:
		d.input.target = true
		await wait_physics_frames(2)
		d.input.target = false
	d.input.call_wheel = true
	await wait_physics_frames(2)
	d.input.call_wheel = false
	check(t.menu_open and t.id == w.dragon.net_id, "R on it, then T, opens the menu")
	t.move_cursor(Vector2(0.0, -90.0))
	d.input.choose = true
	await wait_physics_frames(2)
	d.input.choose = false
	await wait_physics_frames(8)


func _quiet(b: WildBrain) -> void:
	b.hunger = 0.0
	b.thirst = 0.0
	b.hours_to_patrol = 1000.0


func _until(done: Callable, seconds: float) -> bool:
	var deadline := game_msec() + int(seconds * 1000.0)
	while game_msec() < deadline:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()

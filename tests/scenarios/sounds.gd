extends Scenario
## Phase 13 task 1: the dragon's body sounds. A dragon walks, takes off,
## flaps, glides down and lands, digs, eats, bites, claws, calls, is hurt
## and dies; each gives its sound through its 3D players (headless: the
## dummy audio driver still plays them). Also the `sound` command.


func timeout_seconds() -> float:
	return 120.0


func _count(s: DragonSounds, id: StringName) -> int:
	return int(s.played.get(id, 0))


## The flattest dry spot near `around` (walking and landing tests need
## level ground: on a slope a walk becomes a glide).
func _flat_land(around: Vector2) -> Vector2:
	var shape := world().shape
	var best := around
	var best_rough := INF
	for ix in range(-6, 7):
		for iz in range(-6, 7):
			var c := around + Vector2(ix, iz) * 40.0
			var h := shape.height_at(c.x, c.y)
			if h < 3.0:
				continue
			var rough := 0.0
			for a in 8:
				for r: float in [12.0, 25.0, 40.0]:
					var p := c + Vector2.from_angle(a * TAU / 8.0) * r
					rough = maxf(rough, absf(shape.height_at(p.x, p.y) - h))
			if rough < best_rough:
				best_rough = rough
				best = c
	note("flat_rough_m", best_rough)
	return best


func run() -> void:
	var d := dragon()
	check(await wait_for_landing(), "The dragon should land on its feet after spawning")
	# Inland, away from water (a dive must land on ground).
	var start := d.global_position
	var inland := _flat_land(world().shape.find_land(Vector2(start.x, start.z) + Vector2(300.0, 300.0)))
	main().session.teleport_local(Vector3(inland.x, world().shape.height_at(inland.x, inland.y) + 1.0, inland.y))
	check(await wait_for_landing(), "It lands inland")
	await wait_physics_frames(20)
	check(ContentRegistry.problems().is_empty(), "Content has no problems: %s" % ", ".join(ContentRegistry.problems()))
	var t0 := Time.get_ticks_msec()
	SoundBank.warm()
	note("bake_ms", Time.get_ticks_msec() - t0)
	var s := d.ensure_sounds()
	s.hear_health = true
	check(d.sounds == s and s.get_parent() == d, "The dragon carries its sounds")
	check(s.get_child_count() == 4, "Four channels: wings, feet, mouth, voice")
	var bus := AudioServer.get_bus_index(&"Effects")
	check(bus >= 0, "The Effects bus exists")
	await wait_frames(30)
	check(s.played.is_empty(), "Standing still is silent (got %s)" % s.played)

	# Walk.
	var walk_from := d.global_position
	d.input.move = Vector2(0.0, 1.0)
	await wait_seconds(3.0)
	check(d.motion.mode == DragonMode.GROUND, "It walked on the ground")
	note("walked_m", d.global_position.distance_to(walk_from))
	note("walk_speed", d.motion.horizontal_speed())
	note("waiting_ticks", d.waiting_ticks)
	d.input.move = Vector2.ZERO
	var steps := _count(s, DragonSoundCues.STEP)
	note("footsteps_3s", steps)
	check(steps >= 4, "Walking gives footfalls (got %d)" % steps)
	var feet: AudioStreamPlayer3D = s.get_node("Feet")
	check(feet.stream is AudioStreamWAV and feet.bus == &"Effects", "Footfalls play a baked stream on Effects")
	check(feet.pitch_scale > 0.8 and feet.pitch_scale < 1.2, "An adult's footfall keeps about its pitch (%.2f)" % feet.pitch_scale)

	# Take off and flap.
	d.input.flap = true
	await wait_seconds(3.0)
	d.input.flap = false
	var beats := _count(s, DragonSoundCues.WING)
	note("wing_beats_3s", beats)
	check(d.motion.mode == DragonMode.AIR, "It flies")
	check(beats >= 2 and beats <= 5, "About %.2f wing beats a second (got %d in 3 s)" % [DragonAnimator.FLAP_RATE, beats])
	check(s.get_node("Wings").stream != null, "The wing channel has a stream")
	# Dive back down and land.
	d.input.descend = true
	var waited := 0.0
	while d.motion.mode == DragonMode.AIR and waited < 15.0:
		await wait_physics_frames(1)
		waited += 1.0 / 60.0
	d.input.descend = false
	await wait_frames(5)
	check(d.motion.mode == DragonMode.GROUND, "It is down again")
	check(_count(s, DragonSoundCues.LAND) == 1, "Landing from a dive thuds once (got %d)" % _count(s, DragonSoundCues.LAND))
	await wait_seconds(0.5)

	# Dig, eat, bite, claw, call.
	d.input.dig = true
	var dig_ticks := 0
	d.input.look_yaw = d.motion.yaw
	for i in 180:
		var forward := Vector3(-sin(d.motion.yaw), 0.0, -cos(d.motion.yaw))
		d.input.dig_target = d.dig_target_toward(d.chest() + forward * 3.0 + Vector3.DOWN * 3.0)
		d.input.move = Vector2(0.0, 0.35) if d.input.dig_target == Vector3.INF else Vector2.ZERO
		await wait_physics_frames(1)
		dig_ticks += 1 if d.digging else 0
	d.input.move = Vector2.ZERO
	note("dig_ticks", dig_ticks)
	d.input.dig = false
	d.input.dig_target = Vector3.INF
	check(_count(s, DragonSoundCues.DIG) >= 2, "Digging crunches (got %d in 3 s)" % _count(s, DragonSoundCues.DIG))
	d.input.eat = true
	await wait_seconds(1.0)
	d.input.eat = false
	check(_count(s, DragonSoundCues.CHOMP) >= 2, "Eating chomps (got %d in 1 s)" % _count(s, DragonSoundCues.CHOMP))
	for key: String in ["bite", "claw", "display"]:
		d.input.set(key, true)
		await wait_physics_frames(3)
		d.input.set(key, false)
		await wait_seconds(0.6)
	check(_count(s, DragonSoundCues.BITE) == 1, "A bite snaps once")
	check(_count(s, DragonSoundCues.CLAW) == 1, "A claw swipes once")
	check(_count(s, DragonSoundCues.CALL) == 1, "A display calls once")
	await wait_seconds(1.5)

	# Hurt, then killed.
	var grunts := _count(s, DragonSoundCues.HURT)
	DebugConsole.execute("hurt 20")
	await wait_frames(5)
	check(_count(s, DragonSoundCues.HURT) == grunts + 1, "Losing health grunts")
	DebugConsole.execute("kill")
	await wait_frames(10)
	check(_count(s, DragonSoundCues.DEATH) == 1, "Dying groans")
	check(_count(s, DragonSoundCues.HURT) == grunts + 1, "Dying is a groan, not a grunt")
	var before := s.played.duplicate()
	d.input.move = Vector2(0.0, 1.0)
	d.input.flap = true
	await wait_seconds(1.0)
	d.input.clear()
	check(s.played == before, "A dead dragon makes no more sounds")

	# The console.
	var listed := DebugConsole.execute("sound")
	check(listed.contains("footstep") and listed.contains("dragon_call"), "`sound` lists the sounds")
	var res := DebugConsole.execute("sound egg_knock 0.5")
	check(res.begins_with("Playing") and _count(s, DragonSoundCues.KNOCK) == 1, "`sound <id>` plays one at the dragon")
	check(DebugConsole.execute("sound nope").begins_with("No sound"), "An unknown sound is refused")
	note("played", s.played)

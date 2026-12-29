extends Scenario
## Phase 6: Mouse 2 strikes with a claw: it hits the animals in front of the
## chest (not behind), has a cooldown and costs stamina; a few strikes kill a
## deer, which leaves a corpse.
const TAGS := ["smoke"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 90.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var fauna := session.fauna
	var player: NetPlayer = session.players[multiplayer.get_unique_id()]
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	fauna.paused = true
	var rabbit_def := ContentRegistry.get_def("fauna", &"rabbit") as FaunaDef
	var fwd := d.motion.forward()
	var side := Vector3(-fwd.z, 0.0, fwd.x)
	var chest := d.chest()
	var front_a := fauna.spawn(rabbit_def, 1.0, chest + fwd * 1.5 + side * 0.8)
	var front_b := fauna.spawn(rabbit_def, 1.0, chest + fwd * 1.5 - side * 0.8)
	var behind := fauna.spawn(rabbit_def, 1.0, d.global_position - fwd * 4.0)
	var stamina := d.vitals.stamina.value
	await _press_claw(d)
	note("claw_1", player.last_claw)
	check(player.last_claw == "hit 2, killed 2", "A strike kills the two rabbits in front (%s)" % player.last_claw)
	check(fauna.sim.get_creature(front_a.id) == null and fauna.sim.get_creature(front_b.id) == null, "Both are dead")
	check(fauna.sim.get_creature(behind.id) != null, "The rabbit behind is untouched")
	check(d.vitals.stamina.value < stamina, "A strike costs stamina")
	var corpses := 0
	for item: FoodItem in world().items.items.values():
		if item.fauna == &"rabbit":
			corpses += 1
	check(corpses == 2, "Two rabbit corpses lie there (%d)" % corpses)
	await _press_claw(d)
	check(player.last_claw == "too fast", "Strikes have a cooldown (%s)" % player.last_claw)

	# A deer takes a few strikes.
	var deer := fauna.spawn(ContentRegistry.get_def("fauna", &"deer"), 1.0, chest + fwd * 2.0)
	var strikes := 0
	for i in 6:
		await wait_seconds(d.def.claw_cooldown + 0.05)
		await _press_claw(d)
		strikes += 1
		if fauna.sim.get_creature(deer.id) == null:
			break
		if i == 0:
			main().dragon_camera.yaw = d.motion.yaw + PI * 0.5
			await wait_frames(2)
			await screenshot("strike")
	note("deer_strikes", strikes)
	check(fauna.sim.get_creature(deer.id) == null, "A few strikes kill a deer (%d)" % strikes)
	check(strikes >= 2, "A deer survives one strike")
	fauna.paused = false


func _press_claw(d: Dragon) -> void:
	d.input.claw = false
	await wait_physics_frames(1)
	d.input.claw = true
	await wait_physics_frames(2)
	d.input.claw = false

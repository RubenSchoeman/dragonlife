extends AbilityScenario
## Side branch feature/attack-anims (docs/design/attack_anims.md): a bite
## and a claw that land send an impact: the attacker lunges and stops, the
## target flinches, the camera shakes (more when struck than striking).
## Misses and fire send none. Claw swipes alternate sides.
## Screenshots (renderer only): bite wind-up, contact, follow-through; claw
## left and right; the deer's flinch.
const TAGS := ["visual"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var d := dragon()
	var s := session()
	var p := player()
	var fx := s.impacts
	check(fx != null, "The session has an impact shower")
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	s.fauna.paused = true
	DebugConsole.execute("setvital stamina 1000")

	# A miss: nothing in reach.
	await _press(d, false)
	await wait_seconds(0.3)
	check(fx.shown == 0, "A claw at the air shows no impact (%d)" % fx.shown)
	if d.model != null:
		check(d.model.animator.claw_side == 1.0, "The first swipe is the right paw")

	# A deer in front: bitten.
	var deer := s.fauna.spawn(fauna_def(&"deer"), 1.0, ahead(3.2))
	await wait_physics_frames(3)
	aim_at(CombatRules.centre(deer))
	var health := deer.health
	await _side_view()
	await _press(d, true, true)
	check(deer.health < health, "The bite lands (%s)" % p.last_bite)
	note("bite", p.last_bite)
	await wait_seconds(0.25)
	check(fx.shown == 1, "One impact is shown (%d)" % fx.shown)
	check(fx.last_target == Vector2i(ImpactFx.Target.CREATURE, deer.id), "The impact names the deer (%s)" % str(fx.last_target))
	if not is_headless():
		# Held in the jaws it is drawn there and does not flinch.
		check(fx.flinches == (0 if p.last_bite.ends_with("holding it") else 1), "The deer flinches unless held (%d)" % fx.flinches)
	check(fx.stops >= 1, "The biter's hit-stop starts (%d)" % fx.stops)
	check(fx.shakes == 1 and fx.last_trauma >= ImpactRules.SHAKE_STRIKING.x and fx.last_trauma <= ImpactRules.SHAKE_STRIKING.y,
			"The camera shakes as the striker (%.2f)" % fx.last_trauma)
	if p.held_creature != 0:
		# Let it go so the claws have something standing to hit.
		d.input.bite = false
		await wait_physics_frames(3)

	# Two claws at it: right, then left.
	var sides := []
	for i in 2:
		await wait_seconds(d.def.claw_cooldown + 0.05)
		if s.fauna.sim.get_creature(deer.id) == null:
			deer = s.fauna.spawn(fauna_def(&"deer"), 1.0, ahead(3.0))
			await wait_physics_frames(3)
		var before := fx.shown
		var flinched := fx.flinches
		await _press(d, false, true, "claw_%d" % i)
		await wait_seconds(0.25)
		check(fx.shown == before + 1, "Claw %d lands with an impact (%s)" % [i, p.last_claw])
		if not is_headless() and not p.last_claw.contains("killed 1"):
			check(fx.flinches == flinched + 1, "The deer flinches at claw %d" % i)
		if d.model != null:
			sides.append(d.model.animator.claw_side)
	if d.model != null:
		check(sides == [-1.0, 1.0], "Swipes alternate: left, right after the first right (%s)" % str(sides))

	# Another dragon: bitten, it flinches; it bites back, the camera shakes harder.
	DebugConsole.execute("npc earth adult 4.5")
	check(s.npcs.size() == 1, "A still NPC dragon in front")
	if s.npcs.is_empty():
		return
	var npc: NpcDragon = s.npcs.values()[0]
	var foe := npc.dragon
	if s.fauna.sim.get_creature(deer.id) != null:
		s.fauna.remove(deer.id)
	await wait_physics_frames(3)
	aim_at(CombatRules.dragon_centre(foe.def, foe.global_position))
	var flinches := fx.flinches
	await wait_seconds(d.def.bite_cooldown + 0.05)
	await _press(d, true)
	await wait_seconds(0.25)
	check(fx.flinches == flinches + 1, "The bitten dragon flinches (%s)" % p.last_bite)
	if foe.model != null:
		check(foe.model.animator.is_held() or foe.model.animator.body_shift.length() > 0.0, "Its pose shows the blow")
	var shakes := fx.shakes
	var said := s.combat.npc_bite(npc)
	note("npc_bite", said)
	await wait_seconds(0.25)
	check(said.begins_with("bit"), "It bites the player (%s)" % said)
	check(fx.shakes == shakes + 1 and fx.last_trauma >= ImpactRules.SHAKE_STRUCK.x,
			"Being bitten shakes the camera, harder (%.2f)" % fx.last_trauma)

	# Fire hurts but sends no impact.
	var shown := fx.shown
	await breathe(0.8)
	await wait_seconds(0.3)
	check(fx.shown == shown, "Breath sends no impact (%d → %d)" % [shown, fx.shown])
	s.fauna.paused = false


func _side_view() -> void:
	if is_headless():
		return
	main().dragon_camera.yaw = dragon().motion.yaw + PI * 0.5
	main().dragon_camera.pitch = -0.15
	main().dragon_camera.distance = 7.0
	await wait_seconds(0.4)


## Presses bite or claw. `shots`: screenshots in the wind-up, at contact and
## in the follow-through (renderer only), named `label`.
func _press(d: Dragon, bite: bool, shots: bool = false, label: String = "bite") -> void:
	d.input.bite = false
	d.input.claw = false
	await wait_physics_frames(2)
	if bite:
		d.input.bite = true
	else:
		d.input.claw = true
	if shots and not is_headless():
		var kind := AttackPose.Kind.BITE if bite else AttackPose.Kind.CLAW
		await wait_seconds(AttackPose.wind(kind))
		await screenshot("%s_windup" % label)
		await screenshot("%s_contact" % label)
		await wait_seconds(0.08)
		await screenshot("%s_through" % label)
	await wait_physics_frames(3)
	d.input.bite = false
	d.input.claw = false
	await wait_physics_frames(2)

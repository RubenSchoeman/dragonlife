extends AbilityScenario
## Side branch feature/tail-sweep (docs/design/tail_sweep.md), task 2: Z
## sweeps the tail. It hits what is behind and beside the hips (a deer
## behind, a rabbit at the side), not what is in front; it costs stamina,
## has a cooldown, shows an impact and runs on the action bar's tail slot.
## Task 3: what it hits is knocked away from the hips (the deer; an NPC
## dragon behind is shoved back a metre or more).
## Screenshots (renderer only): wind-up, contact, follow-through.


func timeout_seconds() -> float:
	return 90.0


func run() -> void:
	var d := dragon()
	var s := session()
	var p := player()
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	s.fauna.paused = true
	var fwd := d.motion.forward()
	var side := Vector3(-fwd.z, 0.0, fwd.x)
	var hips := TailRules.hips(d.def, d.global_position, d.motion.yaw)
	var behind := s.fauna.spawn(fauna_def(&"deer"), 1.0, _ground(hips - fwd * 2.5))
	var front := s.fauna.spawn(fauna_def(&"deer"), 1.0, ahead(3.0))
	await wait_physics_frames(3)
	var behind_health := behind.health
	var front_health := front.health
	var stamina := d.vitals.stamina.value
	var shown := s.impacts.shown
	await _side_view()
	await _press(d, true)
	note("tail_1", p.last_tail)
	check(p.last_tail.begins_with("hit 1"), "One sweep hits the one deer behind (%s)" % p.last_tail)
	check(behind.health < behind_health and behind.health > 0.0,
			"The deer behind is hurt, not killed (%.0f of %.0f)" % [behind.health, behind_health])
	check(front.health == front_health, "The deer in front is untouched")
	var knock := behind.effects.knock_velocity()
	var away := Vector3(behind.position.x - hips.x, 0.0, behind.position.z - hips.z).normalized()
	note("deer_knock", knock.length())
	check(knock.length() > d.def.tail_knock * 0.9 and Vector3(knock.x, 0.0, knock.z).normalized().dot(away) > 0.9,
			"The deer is knocked away from the hips (%.1f m/s, %s)" % [knock.length(), knock])
	check(front.effects.knock_velocity() == Vector3.ZERO, "The one in front is not")
	check(d.vitals.stamina.value < stamina, "A sweep costs stamina (%.1f → %.1f)" % [stamina, d.vitals.stamina.value])
	check(d.cooldowns.fraction(ActionCooldowns.TAIL) > 0.0, "The tail slot's cooldown sweep runs")
	await wait_seconds(0.3)
	check(s.impacts.shown > shown, "The blow shows an impact (%d)" % s.impacts.shown)
	if d.model != null:
		check(d.model.animator.tail_side == 1.0, "The first sweep is cocked to the right")

	await _press(d)
	check(p.last_tail == "too fast", "Sweeps have a cooldown (%s)" % p.last_tail)

	# A rabbit at the side: in the arc.
	s.fauna.remove(behind.id)
	var rabbit := s.fauna.spawn(fauna_def(&"rabbit"), 1.0, _ground(TailRules.hips(d.def, d.global_position, d.motion.yaw) + side * 2.5))
	await wait_physics_frames(3)
	await wait_seconds(d.def.tail_cooldown)
	await _press(d)
	note("tail_2", p.last_tail)
	check(p.last_tail == "hit 1, killed 1", "A sweep kills the rabbit at the side (%s)" % p.last_tail)
	check(s.fauna.sim.get_creature(rabbit.id) == null, "It is dead")
	check(front.health == front_health, "The deer in front is still untouched")
	if d.model != null:
		check(d.model.animator.tail_side == -1.0, "Sweeps alternate sides")
	note("tails", p.tails)

	# The console sweeps too.
	await wait_seconds(d.def.tail_cooldown)
	var said := DebugConsole.execute("tail")
	check(said.contains("hit 0"), "Console `tail` sweeps (%s)" % said)

	# An NPC dragon behind: hurt and shoved back.
	s.fauna.remove(front.id)
	hips = TailRules.hips(d.def, d.global_position, d.motion.yaw)
	var foe := NpcCommands.spawn_still(s, DragonDef.load_by_id(&"earth"), GrowthRules.adult(GrowthRules.stages()), _ground(hips - fwd * 3.0), d.motion.yaw)
	await wait_seconds(0.5)
	var from_hips := _flat_distance(foe.global_position, hips)
	var foe_health := foe.vitals.health.value
	await wait_seconds(d.def.tail_cooldown)
	await _press(d)
	note("tail_npc", p.last_tail)
	check(p.last_tail.begins_with("hit 1"), "The sweep hits the dragon behind (%s)" % p.last_tail)
	check(foe.vitals.health.value < foe_health, "It is hurt (%.0f → %.0f)" % [foe_health, foe.vitals.health.value])
	await wait_seconds(0.5)
	var moved := _flat_distance(foe.global_position, hips) - from_hips
	note("npc_knocked_m", moved)
	check(moved > 0.8, "It is shoved back (%.2f m)" % moved)
	s.fauna.paused = false


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _ground(at: Vector3) -> Vector3:
	return Vector3(at.x, world().shape.height_at(at.x, at.z) + 0.2, at.z)


func _side_view() -> void:
	if is_headless():
		return
	main().dragon_camera.yaw = dragon().motion.yaw + PI * 0.5
	main().dragon_camera.pitch = -0.25
	main().dragon_camera.distance = 9.0
	await wait_seconds(0.4)


## Presses Z. `shots`: screenshots in the wind-up, at contact and in the
## follow-through (renderer only).
func _press(d: Dragon, shots: bool = false) -> void:
	d.input.tail = false
	await wait_physics_frames(2)
	d.input.tail = true
	if shots and not is_headless():
		await wait_seconds(AttackPose.TAIL_WIND)
		await screenshot("tail_windup")
		await wait_seconds(AttackPose.TAIL_CONTACT - AttackPose.TAIL_WIND)
		await screenshot("tail_contact")
		await wait_seconds(0.1)
		await screenshot("tail_through")
	await wait_physics_frames(3)
	d.input.tail = false
	await wait_physics_frames(2)

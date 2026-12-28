extends AbilityScenario
## Side branch feature/wing-gust (docs/design/wing_gust.md), task 2: V beats
## the wings in one big downstroke. What is in the cone in front is blown
## back (a deer, a wolf), what is behind is not; a big NPC dragon in front is
## pushed back; it costs stamina, has a cooldown, runs on the action bar's
## gust slot and shows dust. No damage.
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
	var chest := d.chest()
	var deer := s.fauna.spawn(fauna_def(&"deer"), 1.0, ahead(5.0))
	var wolf := s.fauna.spawn(fauna_def(&"wolf"), 1.0, ahead(3.5) + Vector3(-fwd.z, 0.0, fwd.x) * 1.0)
	var behind := s.fauna.spawn(fauna_def(&"deer"), 1.0, ahead(-5.0))
	await wait_physics_frames(3)
	var deer_health := deer.health
	var stamina := d.vitals.stamina.value
	var bursts := world().gust_fx.bursts if world().gust_fx != null else 0
	await _side_view()
	await _press(d, true)
	note("gust_1", p.last_gust)
	check(p.last_gust.begins_with("blew 2"), "One gust blows the deer and the wolf in front (%s)" % p.last_gust)
	check(deer.health == deer_health, "A gust does no damage")
	var knock := deer.effects.knock_velocity()
	var away := Vector3(deer.position.x - chest.x, 0.0, deer.position.z - chest.z).normalized()
	note("deer_knock", knock.length())
	check(knock.length() > d.def.gust_knock * 0.5 and Vector3(knock.x, 0.0, knock.z).normalized().dot(away) > 0.9,
			"The deer is blown away from the chest (%.1f m/s, %s)" % [knock.length(), knock])
	check(wolf.effects.knock_velocity().length() > 0.0, "So is the wolf")
	check(behind.effects.knock_velocity() == Vector3.ZERO, "The deer behind is not")
	check(d.vitals.stamina.value < stamina, "A gust costs stamina (%.1f → %.1f)" % [stamina, d.vitals.stamina.value])
	check(d.cooldowns.fraction(ActionCooldowns.GUST) > 0.0, "The gust slot's cooldown sweep runs")
	if world().gust_fx != null:
		await wait_seconds(AttackPose.GUST_CONTACT)
		check(world().gust_fx.bursts > bursts, "Dust is blown along the cone (%d)" % world().gust_fx.bursts)

	await _press(d)
	check(p.last_gust == "too fast", "Gusts have a cooldown (%s)" % p.last_gust)

	# The console gusts too.
	await wait_seconds(d.def.gust_cooldown)
	var said := DebugConsole.execute("gust")
	note("gust_console", said)
	check(said.begins_with("Gust: blew"), "Console `gust` gusts (%s)" % said)
	for c: Creature in [deer, wolf, behind]:
		s.fauna.remove(c.id)

	# A big NPC dragon in front: pushed back, not hurt.
	var foe := NpcCommands.spawn_still(s, DragonDef.load_by_id(&"earth"), GrowthRules.adult(GrowthRules.stages()), _ground(chest + fwd * 5.0), d.motion.yaw)
	await wait_seconds(0.5)
	var from_chest := _flat_distance(foe.global_position, chest)
	var foe_health := foe.vitals.health.value
	await wait_seconds(d.def.gust_cooldown)
	await _press(d)
	note("gust_npc", p.last_gust)
	check(p.last_gust.begins_with("blew 1"), "The gust reaches the dragon in front (%s)" % p.last_gust)
	await wait_seconds(0.7)
	check(foe.vitals.health.value == foe_health, "It is not hurt")
	var moved := _flat_distance(foe.global_position, chest) - from_chest
	note("npc_pushed_m", moved)
	check(moved > 0.8, "It is pushed back (%.2f m)" % moved)
	DebugConsole.execute("npc clear")
	s.fauna.paused = false


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _ground(at: Vector3) -> Vector3:
	return Vector3(at.x, world().shape.height_at(at.x, at.z) + 0.2, at.z)


func _side_view() -> void:
	if is_headless():
		return
	main().dragon_camera.yaw = dragon().motion.yaw + PI * 0.6
	main().dragon_camera.pitch = -0.2
	main().dragon_camera.distance = 12.0
	await wait_seconds(0.4)


## Presses V. `shots`: screenshots in the wind-up, at contact and in the
## follow-through (renderer only).
func _press(d: Dragon, shots: bool = false) -> void:
	d.input.gust = false
	await wait_physics_frames(2)
	d.input.gust = true
	if shots and not is_headless():
		await wait_seconds(AttackPose.GUST_WIND)
		await screenshot("gust_windup")
		await wait_seconds(AttackPose.GUST_CONTACT - AttackPose.GUST_WIND)
		await screenshot("gust_contact")
		await wait_seconds(0.15)
		await screenshot("gust_through")
	await wait_physics_frames(3)
	d.input.gust = false
	await wait_physics_frames(2)

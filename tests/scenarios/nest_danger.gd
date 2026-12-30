extends Scenario
## Phase 9 task 5: dangers at the nest. A deer takes no notice of an egg, a
## wolf comes for it: unguarded, the egg is killed and leaves a broken
## shell, and a new egg starts. With the mother there the wolf is dealt
## with. She fights a dragon that is not family near the nest, whatever its
## size, leaves one further off alone until it hurts her, and never minds
## her own young. Wild dragons leave the young and the mother at their
## nest alone, but not a grown dragon. Screenshots: broken, fight.
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []

const START_STAGE := &"egg"


func timeout_seconds() -> float:
	return 600.0


func run() -> void:
	var d := dragon()
	var s := main().session
	var service := s.mothers
	var sim := s.fauna.sim
	var me := multiplayer.get_unique_id()
	var player: NetPlayer = s.players[me]
	var nest := world().nests.ground_of(d.species)
	check(nest != Vector3.INF and d.is_egg(), "The player is an egg in its nest (%s)" % d.stage.id)
	if nest == Vector3.INF:
		return
	check(await wait_for_landing(60.0), "The egg rests in the nest")
	var full := d.vitals.health.max_value
	note("egg_health", full)
	var wolf_def := ContentRegistry.get_def("fauna", &"wolf") as FaunaDef
	var side := Vector3(1.0, 0.0, 0.0)

	# A deer is not afraid of an egg.
	var deer := s.fauna.spawn(ContentRegistry.get_def("fauna", &"deer") as FaunaDef, 1.0, _ground(d.global_position + side * 9.0))
	var fled := [false]
	await _until(func() -> bool:
		fled[0] = fled[0] or deer.state == Creature.State.FLEE
		return false, 2.0)
	check(not fled[0], "A deer takes no notice of an egg")
	s.fauna.remove(deer.id)

	# No mother: a wolf kills the egg.
	var wolf := s.fauna.spawn(wolf_def, 1.0, _ground(d.global_position + side * 18.0))
	var t0 := game_msec()
	check(await _until(func() -> bool: return d.vitals.health.value < full, 10.0), "A wolf comes for the egg and bites it (%s)" % Creature.State.keys()[wolf.state])
	note("first_bite_seconds", (game_msec() - t0) / 1000.0)
	check(await _until(func() -> bool: return d.vitals.dead, 15.0), "It kills the egg (health %.0f)" % d.vitals.health.value)
	note("egg_dead_seconds", (game_msec() - t0) / 1000.0)
	var deaths := player.deaths
	await wait_frames(3)
	if World.has_visuals():
		check(d.get_parent().get_node_or_null("BrokenShells") != null, "The broken shell lies there")
		check(d.egg_model != null and not d.egg_model.visible, "and the egg is gone")
	if not is_headless():
		main().dragon_camera.pitch = -0.5
		await wait_seconds(0.5)
	s.fauna.remove(wolf.id)
	check(await _until(func() -> bool: return not d.vitals.dead, Session.RESPAWN_SECONDS + 3.0), "A new egg starts in the nest")
	var bodies := 0
	for item: FoodItem in world().items.items.values():
		bodies += 1 if item.dragon_type != &"" else 0
	check(d.is_egg() and bodies == 0 and player.deaths >= deaths, "A dead egg leaves no body (%d)" % bodies)
	await wait_frames(3)
	if World.has_visuals():
		check(d.egg_model != null and d.egg_model.visible, "The new egg is drawn")

	# With the mother on guard a wolf does not get the egg.
	service.enabled = true
	check(await _until(func() -> bool: return service.mother_of(d.species.id) != null, 5.0), "The mother comes")
	var m := service.mother_of(d.species.id)
	if m == null:
		return
	var md := m.dragon
	check(await _until(func() -> bool: return m.brain.state == MotherBrain.State.GUARD, 60.0), "and guards (%s)" % m.brain.state_name())
	check(await wait_for_landing(30.0), "The new egg rests")
	var out := (nest - m.brain.post).normalized()
	wolf = s.fauna.spawn(wolf_def, 1.0, _ground(nest + out * 22.0))
	var wolf_id := wolf.id
	var chased := [false]
	var gone := await _until(func() -> bool:
		chased[0] = chased[0] or m.brain.state == MotherBrain.State.CHASE
		var c := sim.get_creature(wolf_id)
		return c == null or _flat(c.position, nest) > MotherService.GUARD_RANGE + 10.0, 40.0)
	note("guarded_egg_health", d.vitals.health.value)
	note("wolf_killed", sim.get_creature(wolf_id) == null)
	check(gone and chased[0], "She runs at the wolf: it is killed or driven off (%d claw strikes, %d kills)" % [m.npc.claws, m.npc.kills])
	check(not d.vitals.dead, "The guarded egg lives (health %.0f of %.0f)" % [d.vitals.health.value, full])
	s.fauna.remove(wolf_id)
	check(await _until(func() -> bool: return m.brain.state == MotherBrain.State.GUARD, 30.0), "She is back on guard (%s)" % m.brain.state_name())

	# A small dragon of another species near the nest: she kills it.
	var other := DragonDef.load_by_id(&"ice" if d.species.id != &"ice" else &"fire")
	var adult := GrowthRules.adult(GrowthRules.stages())
	var small := NpcCommands.spawn_still(s, other, GrowthRules.by_id(&"juvenile"), _ground(nest + out * 22.0), 0.0)
	var small_id := small.net_id
	check(await _until(func() -> bool: return m.brain.state == MotherBrain.State.FIGHT, 1.0), "A strange juvenile 22 m from the nest: she fights (%s)" % m.brain.state_name())
	check(m.brain.foe == small_id, "She minds that dragon")
	if not is_headless():
		await _until(func() -> bool: return m.npc.claws + m.npc.bites > 0 or not s.dragons.has(small_id), 10.0)
		await _shot("fight", md)
	t0 = game_msec()
	var kills := m.npc.kills
	check(await _until(func() -> bool: return not s.dragons.has(small_id), 30.0), "and kills it")
	note("juvenile_dead_seconds", (game_msec() - t0) / 1000.0)
	# (One that burns to death after her breath is not counted.)
	check(m.npc.kills == kills + 1 or m.npc.breath_seconds > 0.0, "by her claw, teeth or breath (%d claws, %d bites, %d shots, %.1f s of breath)" % [m.npc.claws, m.npc.bites, m.npc.shots, m.npc.breath_seconds])
	check(await _until(func() -> bool: return m.brain.state == MotherBrain.State.GUARD, 30.0), "Then she goes back to her post (%s)" % m.brain.state_name())
	check(DebugConsole.execute("mother").contains("1 fights"), "mother counts the fight")

	# Whatever its size: an adult is attacked at once, without a warning.
	var big := NpcCommands.spawn_still(s, other, adult, _ground(nest + out * 30.0), 0.0)
	check(await _until(func() -> bool: return m.brain.state == MotherBrain.State.FIGHT and m.brain.foe == big.net_id, 1.0), "A strange adult 30 m from the nest is attacked at once (%s)" % m.brain.state_name())
	check(await _until(func() -> bool: return big.vitals.health.value < big.vitals.health.max_value, 15.0), "and hurt")
	check(DebugConsole.execute("mother").contains("fighting"), "mother says she is fighting")
	DebugConsole.execute("npc clear")
	check(await _until(func() -> bool: return m.brain.state == MotherBrain.State.GUARD, 30.0), "It gone, she returns (%s)" % m.brain.state_name())

	# Further off a dragon is left alone, until it hurts her.
	var far := NpcCommands.spawn_still(s, other, adult, _ground(nest + out * 65.0), 0.0)
	await wait_seconds(2.0)
	check(m.brain.state == MotherBrain.State.GUARD and m.foe_id == 0, "A dragon 65 m off is left alone (%s)" % m.brain.state_name())
	s.combat.hurt_dragon(md, 5.0, far)
	check(await _until(func() -> bool: return m.brain.state == MotherBrain.State.FIGHT and m.brain.foe == far.net_id, 1.0), "It hurts her: she turns on it (%s)" % m.brain.state_name())
	check(await _until(func() -> bool: return far.vitals.health.value < far.vitals.health.max_value, 20.0), "and strikes back")
	DebugConsole.execute("npc clear")
	check(await _until(func() -> bool: return m.brain.state == MotherBrain.State.GUARD, 40.0), "Back on guard (%s)" % m.brain.state_name())

	# Her own young are never foes.
	DebugConsole.execute("grow juvenile")
	await wait_seconds(2.0)
	check(m.foe_id == 0 and m.brain.state != MotherBrain.State.FIGHT and m.brain.fights == 3, "Her own juvenile is no foe (%s)" % m.brain.state_name())

	# Wild dragons and the nest: the young and the mother have peace there.
	var wild := s.wild
	var w := wild.spawn_at(d.species, adult, _ground(nest + out * 100.0))
	w.brain.hours_to_patrol = 1000.0
	w.brain.hunger = 0.0
	w.brain.thirst = 0.0
	await wait_seconds(3.0)
	check(w.foe_id == 0 and w.brain.state == WildBrain.State.REST, "A wild adult 100 m off leaves the juvenile and the mother at their nest alone (%s)" % w.brain.state_name())
	check(m.brain.state != MotherBrain.State.FIGHT, "and she leaves it alone")
	# A wild one that comes too near is attacked.
	var fights := m.brain.fights
	var w2 := wild.spawn_at(other, GrowthRules.by_id(&"juvenile"), _ground(nest - out * 25.0))
	var w2_id := w2.dragon.net_id
	check(await _until(func() -> bool: return m.brain.fights > fights, 2.0), "A wild juvenile 25 m from the nest: she goes for it")
	check(await _until(func() -> bool: return not s.dragons.has(w2_id) or w2.brain.flees > 0, 20.0), "It flees or dies (%s)" % w2.brain.state_name())
	note("wild_juvenile_killed", not s.dragons.has(w2_id))
	# A grown dragon gets no shelter at its nest.
	DebugConsole.execute("creative on")
	DebugConsole.execute("grow adult")
	check(await _until(func() -> bool: return w.foe_id == d.net_id, 3.0), "Grown up, the player at its nest is the wild adult's business (%s)" % w.brain.state_name())
	wild.clear()
	service.enabled = false
	DebugConsole.execute("creative off")


func _ground(at: Vector3) -> Vector3:
	return Vector3(at.x, world().shape.height_at(at.x, at.z), at.z)


## Waits until `done` returns true; false after `seconds`.
func _until(done: Callable, seconds: float) -> bool:
	var deadline := game_msec() + int(seconds * 1000.0)
	while game_msec() < deadline:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## The camera looks past the player's dragon at `at`.
func _shot(label: String, at: Dragon) -> void:
	var d := dragon()
	var to := at.global_position - d.global_position
	main().dragon_camera.yaw = atan2(-to.x, -to.z)
	main().dragon_camera.pitch = -0.2
	await wait_seconds(0.8)

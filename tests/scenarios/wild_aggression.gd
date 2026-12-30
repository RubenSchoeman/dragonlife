extends AbilityScenario
## Phase 9 task 4: wild dragons judge other dragons by size. An adult warns
## an adult player (faces it, steps up to it) and lets it go when it
## leaves; it attacks one that stays, and one that strikes it at once; it
## kills a much smaller dragon in its territory with claw, teeth and its
## ability; a juvenile flees from an adult; `wild calm` switches it all
## off. Screenshots: warning, attack, fleeing.
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []
## The lair on the test level: open ground south-east, nothing in the way
## for hundreds of metres east (the pillar by the spawn was).
const LAIR_FROM_OPEN_GROUND := Vector2(20.0, 200.0)


func timeout_seconds() -> float:
	return 600.0


func run() -> void:
	var d := dragon()
	var s := session()
	var service := s.wild
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	var adult := GrowthRules.adult(GrowthRules.stages())
	var lair := open_ground(LAIR_FROM_OPEN_GROUND)
	var side := Vector3(1.0, 0.0, 0.0)
	var out := Vector3(0.0, 0.0, 1.0)
	var away := lair + side * 600.0
	note("lair", lair)

	# An adult of about the player's size: it warns.
	_go(lair + side * 30.0)
	check(await wait_for_landing(30.0), "The player lands 30 m from the lair")
	var w := service.spawn_at(DragonDef.load_by_id(&"earth"), adult, lair)
	var wd := w.dragon
	var brain := w.brain
	_quiet(brain)
	note("size_ratio", AggressionRules.size_ratio(wd.def, d.def))
	check(await _until(func() -> bool: return brain.state == WildBrain.State.WARN, 2.0), "A wild adult warns an adult player in its territory (%s)" % brain.state_name())
	check(w.foe_id == d.net_id and brain.foe == d.net_id, "It minds the player's dragon")
	await wait_seconds(4.0)
	var facing := absf(angle_difference(wd.motion.yaw, WildBrain._yaw_to(wd.global_position, d.global_position)))
	check(facing < 0.3, "It faces the player (%.2f rad off)" % facing)
	check(Territories.flat(wd.global_position, d.global_position) < WildBrain.WARN_DISTANCE + 3.0, "from %.0f m (%.1f m)" % [
			WildBrain.WARN_DISTANCE, Territories.flat(wd.global_position, d.global_position)])
	check(brain.state == WildBrain.State.WARN and w.npc.claws + w.npc.bites == 0 and d.vitals.health.value >= d.vitals.health.max_value - 0.01,
			"It does not strike while it warns")
	check(main().session.cues.count(&"growl") >= 1, "It growls a warning (%s)" % [main().session.cues.played])
	if not is_headless():
		await _shot("warning", wd)

	# The player leaves: it goes home.
	_go(away)
	check(await _until(func() -> bool: return brain.state == WildBrain.State.REST, 60.0), "The player gone, it goes back to its lair (%s)" % brain.state_name())
	check(brain.attacks == 0 and brain.warnings == 1, "It warned once and did not attack")

	# The player comes back and stays: after the warning it attacks.
	_go(lair + side * 30.0)
	await wait_for_landing(30.0)
	# Timed from the start of the warning (it may begin before the landing
	# wait is over, more so with other games beside this one).
	await _until(func() -> bool: return brain.state == WildBrain.State.WARN, 2.0)
	var t0 := game_msec() - int(brain._timer * 1000.0)
	check(await _until(func() -> bool: return brain.state == WildBrain.State.ATTACK, brain.warn_seconds + 4.0), "The player stays: it attacks (%s)" % brain.state_name())
	var warned := (game_msec() - t0) / 1000.0
	note("warned_seconds", warned)
	check(warned > brain.warn_seconds - 2.0, "after about %.0f s of warning (%.1f s)" % [brain.warn_seconds, warned])
	var hurt := await _until(func() -> bool: return d.vitals.health.value < d.vitals.health.max_value - 1.0, 20.0)
	note("first_hit_seconds", (game_msec() - t0) / 1000.0 - warned)
	note("attack_claws", w.npc.claws)
	note("attack_bites", w.npc.bites)
	note("attack_shots", w.npc.shots)
	check(hurt, "It hurts the player (health %.0f of %.0f; %d claw strikes, %d bites, %d shots)" % [
			d.vitals.health.value, d.vitals.health.max_value, w.npc.claws, w.npc.bites, w.npc.shots])
	DebugConsole.execute("creative on")
	if not is_headless():
		await _shot("attack", wd)
	_go(away)
	check(await _until(func() -> bool: return brain.state == WildBrain.State.REST, 60.0), "Out of sight, it gives up and goes home (%s)" % brain.state_name())

	# Struck, it fights back at once.
	_go(lair + side * 30.0)
	await wait_for_landing(30.0)
	check(await _until(func() -> bool: return brain.state == WildBrain.State.WARN, 2.0), "Back again, it warns again (%s)" % brain.state_name())
	var attacks := brain.attacks
	w.npc.hurt(5.0, d.net_id)
	check(await _until(func() -> bool: return brain.state == WildBrain.State.ATTACK, 1.0) and brain.attacks == attacks + 1,
			"Struck by the player, it attacks at once (%s)" % brain.state_name())
	check(d.vitals.health.value >= d.vitals.health.max_value - 0.01, "Creative mode keeps the player whole")
	_go(away)
	check(await _until(func() -> bool: return brain.state == WildBrain.State.REST, 90.0), "The player out of sight, it goes home (%s)" % brain.state_name())
	# The player watches from beyond its sight.
	_go(lair + side * 170.0)
	await wait_seconds(1.0)
	check(brain.state == WildBrain.State.REST and w.foe_id == 0, "A dragon %.0f m off is no matter to it" % Territories.flat(d.global_position, wd.global_position))

	# A much smaller dragon in its territory: attacked without warning, killed.
	var warnings := brain.warnings
	var small := NpcCommands.spawn_still(s, DragonDef.load_by_id(&"fire"), GrowthRules.by_id(&"juvenile"), _ground(lair + out * 40.0), 0.0)
	var small_id := small.net_id
	check(await _until(func() -> bool: return brain.state == WildBrain.State.ATTACK and w.foe_id == small_id, 2.0), "It attacks a juvenile in its territory (%s)" % brain.state_name())
	check(brain.warnings == warnings, "without a warning")
	t0 = game_msec()
	var killed := await _until(func() -> bool: return not s.dragons.has(small_id), 60.0)
	note("kill_seconds", (game_msec() - t0) / 1000.0)
	note("kill_claws_bites_shots", [w.npc.claws, w.npc.bites, w.npc.shots])
	check(killed and w.npc.kills >= 1, "and kills it (%d kills)" % w.npc.kills)
	check(w.npc.shots > 0, "It spat rocks in the fight (%d shots, ability bar %.0f)" % [w.npc.shots, wd.vitals.energy.value])
	check(_dragon_corpse() != null, "The juvenile's body lies there")
	check(await _until(func() -> bool: return brain.state == WildBrain.State.REST, 60.0), "Then it goes home (%s)" % brain.state_name())
	service.clear()
	_clear_corpses()

	# A wild juvenile flees from the adult player.
	var here := d.global_position
	var j := service.spawn_at(DragonDef.load_by_id(&"ice"), GrowthRules.by_id(&"juvenile"), _ground(here + out * 30.0))
	_quiet(j.brain)
	check(await _until(func() -> bool: return j.brain.state == WildBrain.State.FLEE, 2.0), "A wild juvenile flees from an adult player (%s)" % j.brain.state_name())
	var gap := Territories.flat(j.dragon.global_position, here)
	await wait_seconds(3.0)
	if not is_headless():
		await _shot("fleeing", j.dragon)
	await wait_seconds(5.0)
	note("fled_metres", Territories.flat(j.dragon.global_position, here) - gap)
	check(j.dragon.motion.mode == DragonMode.AIR, "in the air")
	check(Territories.flat(j.dragon.global_position, here) > gap + 40.0, "It is %.0f m further off after 8 s" % (Territories.flat(j.dragon.global_position, here) - gap))
	check(j.npc.claws + j.npc.bites == 0 and j.brain.attacks == 0, "It does not fight")
	service.clear()

	# A fire dragon breathes fire in its fight; an adolescent is warned first.
	var f := service.spawn_at(DragonDef.load_by_id(&"fire"), adult, lair)
	_quiet(f.brain)
	f.brain.warn_seconds = 2.0
	var other := NpcCommands.spawn_still(s, DragonDef.load_by_id(&"water"), GrowthRules.by_id(&"adolescent"), _ground(lair + out * 30.0), 0.0)
	var other_npc := s.npc_of(other)
	check(await _until(func() -> bool: return f.brain.state == WildBrain.State.WARN, 2.0), "A wild adult warns an adolescent (%s)" % f.brain.state_name())
	var breathed := [false]
	var burnt := await _until(func() -> bool:
		breathed[0] = breathed[0] or f.dragon.breathing
		return other_npc.effects.is_burning() or not s.dragons.has(other.net_id), 30.0)
	note("breath_seconds", f.npc.breath_seconds)
	check(f.brain.attacks == 1, "then attacks it")
	check(breathed[0] and f.npc.breath_seconds > 0.0, "It breathes fire (%.1f s so far)" % f.npc.breath_seconds)
	check(burnt, "and sets the other burning")
	check(other_npc.hits > 0 and other_npc.last_attacker == f.dragon.net_id, "The other knows who hurt it")

	# `wild calm`: no notice of other dragons.
	var said := DebugConsole.execute("wild calm")
	check(said.contains("no notice"), "wild calm (%s)" % said)
	check(await _until(func() -> bool: return f.brain.state != WildBrain.State.ATTACK and f.brain.state != WildBrain.State.WARN, 2.0),
			"Calm, it leaves the other alone (%s)" % f.brain.state_name())
	said = DebugConsole.execute("wild")
	note("wild_command", said)
	check(said.contains("1 attacks"), "wild shows warnings, attacks and flights")
	said = DebugConsole.execute("wild fierce")
	check(service.aggressive, "wild fierce (%s)" % said)
	DebugConsole.execute("npc clear")
	service.clear()


## Fed, watered and not about to fly a round.
func _quiet(brain: WildBrain) -> void:
	brain.hunger = 0.0
	brain.thirst = 0.0
	brain.hours_to_patrol = 1000.0


## Puts the player's dragon just over the ground (or the water) at `at`.
func _go(at: Vector3) -> void:
	var h := maxf(world().shape.height_at(at.x, at.z), TerrainShape.SEA_LEVEL)
	session().teleport_local(Vector3(at.x, h + 1.5, at.z))


func _ground(at: Vector3) -> Vector3:
	return Vector3(at.x, world().shape.height_at(at.x, at.z), at.z)


func _dragon_corpse() -> FoodItem:
	for item: FoodItem in world().items.items.values():
		if item.dragon_type != &"":
			return item
	return null


func _clear_corpses() -> void:
	for item: FoodItem in world().items.items.values():
		session().remove_food(item.id)


## Waits until `done` returns true; false after `seconds`.
func _until(done: Callable, seconds: float) -> bool:
	var deadline := game_msec() + int(seconds * 1000.0)
	while game_msec() < deadline:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()


## A picture of `at` and the player's dragon from the side, a little above.
func _shot(label: String, at: Dragon) -> void:
	var d := dragon()
	var a := at.global_position
	var b := d.global_position
	var mid := (a + b) * 0.5
	var along := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var apart := minf(along.length(), 60.0)
	var across := Vector3(-along.z, 0.0, along.x).normalized() if along.length() > 0.1 else Vector3.RIGHT
	var cam := camera()
	cam.global_position = (a if along.length() > 60.0 else mid) + across * (apart * 0.6 + 14.0) + Vector3.UP * 7.0
	cam.look_at((a if along.length() > 60.0 else mid) + Vector3.UP * 2.0)
	await wait_seconds(0.8)
	dragon()

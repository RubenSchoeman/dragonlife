extends AbilityScenario
## Phase 9 task 1: dragons hurt dragons. A still NPC dragon in front of the
## player is bitten, clawed and burnt (creative mode does not protect it),
## is listed by `npc`, dies and leaves its body; a hatchling dies of a bite
## or two; a dragon that counts the player's species as family cannot be
## hurt; a water jet shoves an NPC dragon; a mother can be killed and her
## nest is then orphaned until `mother on`.
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []


func timeout_seconds() -> float:
	return 180.0


func wants_mother() -> bool:
	return true


func run() -> void:
	var d := dragon()
	var s := session()
	var p := player()
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	check(s.npcs.is_empty() and DebugConsole.execute("npc") == "No NPC dragons", "No NPC dragons to begin with")

	# A still adult earth dragon in reach of teeth and claws.
	var said := DebugConsole.execute("npc earth adult 4.5")
	note("npc_command", said)
	check(s.npcs.size() == 1, "npc earth adult 4.5 makes one (%s)" % said)
	if s.npcs.is_empty():
		return
	var npc: NpcDragon = s.npcs.values()[0]
	var foe := npc.dragon
	var foe_id := foe.net_id
	check(foe.owner_peer == 0 and foe.species.id == &"earth" and foe.stage.id == &"adult", "an earth adult nobody plays")
	check(s.dragons.get(foe_id) == foe, "known to the session like any dragon")
	await wait_physics_frames(3)
	var ground := world().shape.height_at(foe.global_position.x, foe.global_position.z)
	check(absf(foe.global_position.y - ground) < 0.3, "standing on the ground (%.2f m off)" % (foe.global_position.y - ground))
	check(absf(angle_difference(foe.motion.yaw, d.motion.yaw + PI)) < 0.1, "facing the player")
	var health := foe.vitals.health
	check(health.is_full() and is_equal_approx(health.max_value, foe.def.max_health), "at full health (%.0f)" % health.value)
	await _shot("still", foe)

	# Bite.
	var before := health.value
	await _press(d, true)
	note("bite", p.last_bite)
	check(p.last_bite == "bit %s" % NpcCommands.STILL_NAME, "A bite reaches it (%s)" % p.last_bite)
	check(is_equal_approx(before - health.value, d.def.bite_damage), "and takes the bite's damage (%.1f)" % (before - health.value))
	check(world().items.carried_by(d.net_id) == null and p.held_creature == 0, "A dragon is not held in the jaws")
	check(npc.last_attacker == d.net_id and npc.hits == 1, "It knows who bit it (dragon %d)" % npc.last_attacker)

	# Claw; creative mode protects players, not NPC dragons.
	DebugConsole.execute("creative on")
	before = health.value
	await _press(d, false)
	note("claw", p.last_claw)
	check(p.last_claw == "hit 1, killed 0", "A claw strike reaches it (%s)" % p.last_claw)
	check(is_equal_approx(before - health.value, d.def.claw_damage), "and takes the claw's damage, in creative mode too (%.1f)" % (before - health.value))
	check(p.dragon_hits == 2, "Both are counted (%d)" % p.dragon_hits)
	said = DebugConsole.execute("npc")
	note("npc_list", said)
	check(said.contains("earth adult") and said.contains("hurt 2 times"), "npc lists it and its wounds")

	# Fire: damage while in the flames, burning after.
	before = health.value
	aim_at(CombatRules.dragon_centre(foe.def, foe.global_position))
	await breathe(1.0)
	var burnt := before - health.value
	note("breath_1s", burnt)
	check(burnt > d.ability.damage_per_second * 0.7, "A second of fire hurts it (%.1f)" % burnt)
	check(npc.effects.is_burning(), "and it burns on")
	check(p.last_ability_hit.contains(NpcCommands.STILL_NAME), "The hit is counted (%s)" % p.last_ability_hit)
	await _shot("burning", foe)
	before = health.value
	await wait_seconds(1.0)
	check(health.value < before - 2.0, "Burning takes more (%.1f in 1 s)" % (before - health.value))
	DebugConsole.execute("creative off")
	DebugConsole.execute("setvital stamina 1000")

	# Kill it: the body stays, the dragon goes.
	var strikes := 0
	while s.npcs.has(foe_id) and strikes < 12:
		await wait_seconds(d.def.claw_cooldown + 0.05)
		DebugConsole.execute("setvital stamina 1000")
		await _press(d, false)
		strikes += 1
	note("claws_to_kill", strikes)
	await wait_physics_frames(3)
	check(not s.npcs.has(foe_id) and not s.dragons.has(foe_id), "Clawed to death, it is removed (%d more strikes, %s)" % [strikes, p.last_claw])
	var body := _body_of(&"earth")
	check(body != null, "Its body lies there")
	if body != null:
		check(body.position.distance_to(d.global_position) < 10.0 and is_equal_approx(body.scale, 1.0), "where it stood, full size")
	await wait_seconds(0.3)

	# A hatchling is a small target with little health: one bite.
	var baby := NpcCommands.spawn_still(s, DragonDef.load_by_id(&"ice"), GrowthRules.by_id(&"hatchling"), d.mouth() + d.motion.forward() * 0.5, d.motion.yaw)
	var baby_id := baby.net_id
	aim_dot_at(CombatRules.dragon_centre(baby.def, baby.global_position))
	await wait_physics_frames(3)
	var bites := 0
	while s.dragons.has(baby_id) and bites < 4:
		await wait_seconds(d.def.bite_cooldown + 0.05)
		await _press(d, true)
		await wait_physics_frames(3)
		bites += 1
	note("bites_to_kill_hatchling", bites)
	check(p.last_bite == "killed %s" % NpcCommands.STILL_NAME and not s.dragons.has(baby_id) and bites <= 2, "A bite or two kills a hatchling (%d, %s)" % [bites, p.last_bite])
	var small := _body_of(&"ice")
	check(small != null and small.scale < 0.5, "It leaves a small body")

	# Family: the player cannot hurt a dragon that counts its species as its own.
	var kin := NpcCommands.spawn_still(s, d.species, GrowthRules.by_id(&"adult"), ahead(4.5), d.motion.yaw + PI)
	s.npc_of(kin).family = d.species.id
	await wait_physics_frames(3)
	await wait_seconds(d.def.claw_cooldown + 0.05)
	await _press(d, false)
	check(p.last_claw == "hit 0, killed 0" and kin.vitals.health.is_full(), "A claw does not touch family (%s)" % p.last_claw)
	aim_at(CombatRules.dragon_centre(kin.def, kin.global_position))
	await breathe(0.5)
	check(kin.vitals.health.is_full() and not s.npc_of(kin).effects.is_burning(), "nor does fire")

	# A water jet shoves an NPC dragon as it shoves a player. It is moved
	# 10 m off first: on flat ground the crosshair stops on the back of an
	# adult 4.5 m off, under the mouth, and the jet points down past it.
	s.npc_of(kin).family = &""
	var target := kin
	s.npc_of(target).pilot.place(ahead(10.0), d.motion.yaw + PI, false)
	await wait_physics_frames(3)
	var start := target.global_position
	DebugConsole.execute("ability water_jet")
	DebugConsole.execute("setvital energy 1000")
	aim_at(CombatRules.dragon_centre(target.def, target.global_position))
	await breathe(1.0)
	await wait_seconds(0.6)
	var pushed := (target.global_position - start).dot(d.motion.forward())
	note("pushed", pushed)
	check(pushed > 3.0, "The jet pushes it away (%.1f m)" % pushed)
	ground = world().shape.height_at(target.global_position.x, target.global_position.z)
	check(absf(target.global_position.y - ground) < 0.3, "along the ground")
	check(DebugConsole.execute("npc clear").begins_with("Removed 1") and s.npcs.is_empty(), "npc clear removes the still ones")

	# A mother can be killed; her nest is then orphaned.
	DebugConsole.execute("egg")
	var mothers := s.mothers
	check(await _until(func() -> bool: return mothers.mother_of(d.species.id) != null, 5.0), "The egg's mother comes")
	var m := mothers.mother_of(d.species.id)
	if m == null:
		return
	var mother_id := m.dragon.net_id
	check(m.npc == s.npc_of(m.dragon) and m.npc.family == d.species.id, "She is an NPC dragon, family to her species")
	var lost := s.combat.hurt_dragon(m.dragon, 40.0)
	check(is_equal_approx(lost, 40.0) and DebugConsole.execute("mother").contains("health %.0f/" % m.dragon.vitals.health.value), "She can be hurt (%.0f)" % lost)
	s.combat.hurt_dragon(m.dragon, 10000.0)
	await wait_physics_frames(3)
	check(mothers.mother_of(d.species.id) == null and not s.dragons.has(mother_id) and mothers.deaths == 1, "and killed")
	check(_body_of(d.species.id) != null, "Her body is left")
	await wait_seconds(1.5)
	check(mothers.mother_of(d.species.id) == null, "No new mother comes at once")
	said = DebugConsole.execute("mother")
	check(said.contains("killed"), "mother says why (%s)" % said)
	DebugConsole.execute("mother on")
	check(await _until(func() -> bool: return mothers.mother_of(d.species.id) != null, 5.0), "mother on brings a new one")
	mothers.enabled = false


## Presses the bite (or claw) key for a few ticks.
func _press(d: Dragon, bite: bool) -> void:
	d.input.bite = false
	d.input.claw = false
	await wait_physics_frames(2)
	if bite:
		d.input.bite = true
	else:
		d.input.claw = true
	await wait_physics_frames(3)
	d.input.bite = false
	d.input.claw = false
	await wait_physics_frames(2)


## A dead dragon of `species` lying in the world, or null.
func _body_of(species: StringName) -> FoodItem:
	for item: FoodItem in world().items.items.values():
		if item.dragon_type == species and item.carried_by == 0:
			return item
	return null


func _until(done: Callable, seconds: float) -> bool:
	var deadline := game_msec() + int(seconds * 1000.0)
	while game_msec() < deadline:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()


## A picture from the side of the two dragons.
func _shot(label: String, at: Dragon) -> void:
	if is_headless():
		return
	var d := dragon()
	var to := at.global_position - d.global_position
	main().dragon_camera.yaw = atan2(-to.x, -to.z) + PI * 0.5
	main().dragon_camera.pitch = -0.2
	await wait_seconds(0.5)

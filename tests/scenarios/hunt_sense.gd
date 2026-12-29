extends Scenario
## Phase 14 task 2: the hunt sense. H starts it (the server agrees); with a
## screen, animals within reach glow, one beyond it does not, and a wild
## dragon glows too; a second press stops it and all go dark, what is left
## charges back and a third press starts that much (owner request
## 2026-11-26); once it runs out a press is refused with a HUD line. Keen senses (task 3) lengthen and
## widen it. A kill of an animal it marked pays double XP, another one
## single (task 4). Screenshot: lit.
## See docs/design/hunting.md.

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const DRAGON_TYPE := &"fire"


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var hunting := session.hunting
	var fauna := session.fauna
	check(await wait_for_landing(60.0), "The dragon lands")
	fauna.paused = true
	var deer := ContentRegistry.get_def("fauna", &"deer") as FaunaDef
	var at := d.global_position
	var fwd := -d.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var near: Array[Creature] = []
	for i in 3:
		var p := at + fwd * (12.0 + i * 6.0) + fwd.cross(Vector3.UP) * (i - 1) * 4.0
		p.y = world().shape.height_at(p.x, p.z)
		near.append(fauna.spawn(deer, 1.0, p))
	var far_at := at + fwd * (d.def.hunt_range + 30.0)
	far_at.y = world().shape.height_at(far_at.x, far_at.z)
	var far := fauna.spawn(deer, 1.0, far_at)
	var wild_at := at - fwd * 20.0
	var wild := session.add_npc_dragon(d.species, WildDragonService.NAME, wild_at + Vector3.UP, 0.0, GrowthRules.by_id(&"adult"), NpcDragon.KIND_STILL)
	await wait_seconds(0.5)

	# Press H.
	d.input.hunt = true
	await wait_physics_frames(2)
	d.input.hunt = false
	check(hunting.started_count == 1 and hunting.is_hunting(multiplayer.get_unique_id()), "A press starts the sense on the server")
	check(hunting.local_active(), "and here")
	await wait_seconds(0.6)
	note("status", DebugConsole.execute("hunt status"))
	if not is_headless():
		var lit_near := 0
		for c in near:
			if hunting.lit_animals.has(c.id):
				lit_near += 1
		check(lit_near == near.size(), "The deer within reach glow (%d of %d)" % [lit_near, near.size()])
		check(not hunting.lit_animals.has(far.id), "One beyond reach does not")
		check(hunting.lit_dragons.has(wild.net_id), "A wild dragon in reach glows")
		var v: CreatureView = fauna.layer().views.get(near[0].id)
		check(v != null and v.find_children("*", "MeshInstance3D", true, false).all(func(m: MeshInstance3D) -> bool: return m.material_overlay == HuntService.animal_material()), "Its parts carry the glow")
		main().dragon_camera.yaw = atan2(-fwd.x, -fwd.z)
		await wait_frames(5)
	else:
		note("headless", "no screen: the glow is not drawn, only the sense's timing is checked")

	# A second press stops it (owner request 2026-11-26); what is left
	# charges back slowly.
	d.input.hunt = true
	await wait_physics_frames(2)
	d.input.hunt = false
	await wait_physics_frames(2)
	check(not hunting.local_active() and not hunting.is_hunting(multiplayer.get_unique_id()) and hunting.stopped_count == 1,
			"A second press stops it, here and on the server")
	var kept := hunting.local_charge()
	note("charge_after_stop", kept)
	check(kept > 0.5 and kept < 1.0, "Most of it is left (%.0f %%)" % (kept * 100.0))
	await wait_frames(3)
	check(hunting.lit_animals.is_empty() and hunting.lit_dragons.is_empty(), "Everything goes dark at once")
	await wait_seconds(1.0)
	check(hunting.local_charge() > kept, "It charges back (%.0f %% -> %.0f %%)" % [kept * 100.0, hunting.local_charge() * 100.0])
	d.input.hunt = true
	await wait_physics_frames(2)
	d.input.hunt = false
	check(hunting.started_count == 2 and hunting.local_active(), "Pressed again, it starts with what is charged")
	var second := hunting.local_seconds
	check(second < d.def.hunt_seconds - 0.1, "and lasts only that long (%.1f s)" % second)

	# A press while it is empty.
	await wait_seconds(second)
	check(not hunting.local_active() and not hunting.is_hunting(multiplayer.get_unique_id()), "It ends after %.1f s" % second)
	await wait_frames(3)
	check(hunting.lit_animals.is_empty() and hunting.lit_dragons.is_empty(), "Everything goes dark")
	d.input.hunt = true
	await wait_physics_frames(2)
	d.input.hunt = false
	var said := "\n".join(session.nesting.current_message())
	check(said.contains("need rest") and hunting.started_count == 2, "A press while it is empty is refused (%s)" % said)
	check(DebugConsole.execute("hunt").begins_with("Hunt sense"), "The console starts it anyway")
	check(hunting.started_count == 3, "and the server agrees")

	# Keen senses (task 3): a rank lengthens and widens the next sense.
	var seconds0 := d.def.hunt_seconds
	var reach0 := d.def.hunt_range
	DebugConsole.execute("xp add %f" % LevelRules.xp_for_level(3))
	var said_up := DebugConsole.execute("upgrade keen_senses")
	var keen := UpgradeRules.by_id(&"keen_senses")
	check(is_equal_approx(d.def.hunt_seconds, seconds0 * (1.0 + keen.senses)) and is_equal_approx(d.def.hunt_range, reach0 * (1.0 + keen.senses)),
			"Keen senses: %.0f s / %.0f m -> %.1f s / %.0f m (%s)" % [seconds0, reach0, d.def.hunt_seconds, d.def.hunt_range, said_up])
	DebugConsole.execute("hunt")
	check(is_equal_approx(hunting.local_seconds, d.def.hunt_seconds) and is_equal_approx(hunting.local_reach, d.def.hunt_range), "The next sense uses them")
	var sense: Dictionary = hunting.senses.get(multiplayer.get_unique_id(), {})
	check(is_equal_approx(float(sense.get("reach", 0.0)), d.def.hunt_range), "on the server too")

	# Hunting XP (task 4): a marked rabbit pays double, an unmarked one single.
	var rabbit_def := ContentRegistry.get_def("fauna", &"rabbit") as FaunaDef
	var player: NetPlayer = session.players[multiplayer.get_unique_id()]
	DebugConsole.execute("hunt")
	await wait_seconds(0.2)
	var marked := fauna.spawn(rabbit_def, 1.0, d.mouth())
	await wait_seconds(0.7)
	var mine: Dictionary = hunting.marks.get(multiplayer.get_unique_id(), {})
	check(mine.has(marked.id), "The server marked the rabbit in reach")
	var xp0 := d.experience.xp
	await _bite(d, player)
	note("bite_marked", player.last_bite)
	var want := LevelRules.hunt_kill_xp(rabbit_def.mass, true)
	check(absf(d.experience.xp - xp0 - want) < 0.01, "A marked kill pays %.1f XP (got %.2f; %s)" % [want, d.experience.xp - xp0, player.last_bite])
	check(not mine.has(marked.id), "Its mark is used up")
	await wait_seconds(d.def.hunt_seconds)
	var plain := fauna.spawn(rabbit_def, 1.0, d.mouth())
	await wait_seconds(0.7)
	check(not (hunting.marks.get(multiplayer.get_unique_id(), {}) as Dictionary).has(plain.id), "A rabbit met after the sense is not marked")
	xp0 = d.experience.xp
	await _bite(d, player)
	check(absf(d.experience.xp - xp0 - LevelRules.kill_xp(rabbit_def.mass)) < 0.01, "An unmarked kill pays the plain %.1f XP (got %.2f)" % [LevelRules.kill_xp(rabbit_def.mass), d.experience.xp - xp0])


## Bites what is at the mouth and drops what it carries.
func _bite(d: Dragon, player: NetPlayer) -> void:
	d.input.bite = true
	await wait_physics_frames(3)
	d.input.bite = false
	await wait_physics_frames(3)
	var corpse := main().session.world.items.carried_by(d.net_id)
	if corpse != null:
		main().session.combat.drop(player)
		main().session.remove_food(corpse.id)

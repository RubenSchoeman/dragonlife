extends Scenario
## Phase 21 task 3: the raid march and attack. An adult's nest 200 m from
## the nearest castle holds two eggs; the dragon stays by them.
## `raid now`: a party (its size from RaidRules.group_size) leaves the gate
## as live humans of the castle (still counted in its garrison), marches to
## the nest, breaks the eggs, turns for home and folds back into the
## garrison; the raid sign goes. A second raid with the dragon at the nest:
## they attack it; one is killed (one fewer in the garrison); the dragon
## leaves (3 km): the party is home at once. Screenshots: march, attack.
## See docs/design/raids.md, "March and attack".
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []

const DRAGON_TYPE := &"fire"


func timeout_seconds() -> float:
	return 240.0


func _raiders() -> Array[Creature]:
	var out: Array[Creature] = []
	for c: Creature in main().session.fauna.sim.creatures.values():
		if c.raid != 0 and c.def is HumanDef:
			out.append(c)
	return out


## Waits (physics frames) until `cond` is true or `timeout` seconds pass.
func _wait_until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		await wait_physics_frames(30)
		t += 0.5
	return cond.call()


## Puts the dragon on the ground at (x, z) (`tp` drops it from 30 m and
## an adult glides off).
func _put(x: float, z: float) -> void:
	main().session.teleport_local(Vector3(x, world().shape.height_at(x, z) + 1.5, z))
	await wait_for_landing(30.0)


func run() -> void:
	var m := main()
	var session := m.session
	var w := world()
	var d := dragon()
	var raids := session.raids
	var fauna := session.fauna
	DebugConsole.execute("grow adult")
	DebugConsole.execute("garrison off")  # only the raiders come out
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	var site := w.castle_sites().nearest(d.global_position, CastleCommands.LOOK)
	check(site != null, "A castle nearby")
	if site == null:
		return
	note("site", site.describe())
	var spot := spot_clear_of_farms(site, 200.0)
	await _put(spot.x, spot.z)
	var nest := session.nesting.add(d.player_name, d.species.id, d.global_position, 0.0, 0.6)
	session.brood.lay(nest)
	session.brood.lay(nest)
	check(session.brood.of_nest(nest.id).size() == 2, "Two eggs in the nest")
	# The dragon stays by them (keeps them warm); they go for the eggs first.
	await _put(nest.position.x + 2.5, nest.position.z)
	raids.update()
	var g := fauna.garrisons.garrison_of(site)
	var left := g.humans_left()
	var size := RaidRules.group_size(raids.level_of(nest), session.settings.raids, g, site.def)

	# 1. The party leaves the gate.
	note("raid_now", DebugConsole.execute("raid now"))
	var p := raids.party_of(nest.id)
	check(not p.is_empty(), "A party marches")
	if p.is_empty():
		return
	var men := _raiders()
	check(men.size() == size and int(p["size"]) == size, "The party is the planned size (%d of %d)" % [men.size(), size])
	var at_gate := true
	for c in men:
		at_gate = at_gate and c.castle == site.id and site.covers(c.position.x, c.position.z)
	check(at_gate, "They set off from inside their castle")
	check(g.humans_left() == left, "They still count in the garrison (%d)" % g.humans_left())
	check(nest.raid_warned, "The raid sign shows while they are out")

	# 2. The march.
	check(await _wait_until(func() -> bool: return raids.party_of(nest.id).get("at_nest", INF) != INF, 90.0),
			"They reach the nest (%s)" % [DebugConsole.execute("raid info")])
	var health0 := d.vitals.health.value
	check(await _wait_until(func() -> bool: return nest.young.is_empty(), 60.0), "They break the eggs")
	check(int(raids.party_of(nest.id).get("struck", 0)) >= 1, "Struck down eggs are counted (%d)" % int(raids.party_of(nest.id).get("struck", 0)))
	check(session.brood.deaths == 2, "Both eggs died (%d)" % session.brood.deaths)
	check(d.vitals.health.value >= health0 - 0.01, "The eggs first: the dragon by them is not hit (%.0f -> %.0f)" % [health0, d.vitals.health.value])
	note("message", "\n".join(session.nesting.current_message()))
	# The dragon flies off out of their reach: nothing left to attack.
	await _put(nest.position.x + 120.0, nest.position.z)

	# 3. Home again.
	check(await _wait_until(func() -> bool: return raids.party_of(nest.id).get("home", true), 30.0), "They turn for home")
	note("why", raids.party_of(nest.id).get("why", ""))
	check(await _wait_until(func() -> bool: return raids.party_of(nest.id).is_empty(), 90.0),
			"They get home (%s)" % [DebugConsole.execute("raid info")])
	check(_raiders().is_empty(), "Nobody is on a raid any more")
	check(g.humans_left() == left, "All home, the garrison is whole (%d)" % g.humans_left())
	check(not nest.raid_warned, "The raid sign is gone")

	# 4. A raid with the dragon at the nest: they go for it.
	await _put(nest.position.x + 3.0, nest.position.z)
	var health := d.vitals.health.value
	DebugConsole.execute("raid now")
	check(not raids.party_of(nest.id).is_empty(), "A second party marches")
	var hit := await _wait_until(func() -> bool: return d.vitals.health.value < health - 1.0, 90.0)
	check(hit, "They attack the dragon at its nest (health %.0f -> %.0f)" % [health, d.vitals.health.value])
	men = _raiders()
	var on_it := 0
	for c in men:
		on_it += 1 if c.target == -d.net_id else 0
	check(on_it > 0, "Raiders target the dragon (%d of %d)" % [on_it, men.size()])
	if not men.is_empty():
		fauna.damage(men[0].id, 1.0e6, -d.net_id)
	check(g.humans_left() == left - 1, "A raider killed: one fewer in the garrison (%d)" % g.humans_left())

	# 5. The dragon leaves: the party is home at once.
	main().session.teleport_local(nest.position + Vector3(3000.0, 200.0, 0.0))
	await wait_physics_frames(5)
	raids.update()
	check(raids.party_of(nest.id).is_empty() and _raiders().is_empty(), "Nobody near: the party folds home")
	check(g.humans_left() == left - 1, "The survivors are back in the counts (%d)" % g.humans_left())
	note("info", DebugConsole.execute("raid info"))

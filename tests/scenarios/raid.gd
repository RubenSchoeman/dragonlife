extends Scenario
## Phase 21 task 5: a whole raid, end to end. An adult builds a nest 200 m
## from the nearest castle and lays two eggs. The castle finds the nest
## (a timer 2-4 days off); `raid warn`: the war horn and the raid sign; the
## clock runs on to the raid time: a party marches out of the gate (from
## the timer, not `raid now`), breaks an egg, the dragon kills one raider,
## the rest turn for home and fold back into the garrison (one short).
## `raid off`: no castle raids the nest, a party out turns home; `raid on`:
## the timer is back. The castle cleared: no raids from it, even days on.
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []

const DRAGON_TYPE := &"fire"


func timeout_seconds() -> float:
	return 300.0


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


## Puts the dragon on the ground at (x, z). Waits (wall clock) for the
## ground's collision there first: under load it was not loaded yet after
## the 2.7 km jump from the spawn.
func _put(x: float, z: float) -> void:
	main().session.teleport_local(Vector3(x, world().shape.height_at(x, z) + 1.5, z))
	var h := await wait_for_ground(x, z, 60.0)
	if not is_nan(h):
		main().session.teleport_local(Vector3(x, h + 1.5, z))
	await wait_for_landing(30.0)


func run() -> void:
	var session := main().session
	var w := world()
	var d := dragon()
	var raids := session.raids
	var fauna := session.fauna
	var clock := w.clock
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
	var g := fauna.garrisons.garrison_of(site)
	var left := g.humans_left()

	# 1. The castle finds the nest.
	raids.update()
	var t := raids.timer_of(nest.id)
	if t.is_empty() or t["castle"] != site.id:
		note("nest_found", {"nest": nest.position, "spot": spot, "dragon": d.global_position,
				"from_castle_m": CastleSites.flat(site.centre, nest.position), "raid_range": site.def.raid_range,
				"humans_left": g.humans_left(), "cleared": g.is_cleared(), "raids": session.settings.raids,
				"info": DebugConsole.execute("raid info")})
	check(not t.is_empty() and t["castle"] == site.id, "Castle %s will raid the nest (%s)" % [site.id, t])
	if t.is_empty() or t["castle"] != site.id:
		return
	var ahead := (float(t["next"]) - clock.seconds) / clock.day_length
	check(ahead >= 2.0 and ahead <= 4.0, "The first raid is 2-4 in-game days off (%.2f)" % ahead)
	note("info", DebugConsole.execute("raid info"))

	# 2. The war horn, then the raid at its time. The dragon keeps the eggs
	# warm (they go for the eggs first).
	await _put(nest.position.x + 2.5, nest.position.z)
	var horns := int(session.cues.played.get(RaidService.HORN, 0)) + int(session.cues.muted.get(RaidService.HORN, 0))
	DebugConsole.execute("raid warn")
	await wait_physics_frames(2)
	check(int(session.cues.played.get(RaidService.HORN, 0)) + int(session.cues.muted.get(RaidService.HORN, 0)) == horns + 1, "The war horn sounds")
	check("\n".join(session.nesting.current_message()).contains("war horn"), "A HUD line tells of it")
	check(nest.raid_warned, "The raid sign shows")
	var size := RaidRules.group_size(raids.level_of(nest), session.settings.raids, g, site.def)
	# The hour to the raid passes (the timer is set due now; a clock jump
	# would chill the eggs).
	raids.set_next(nest.id, clock.seconds)
	raids.update()
	var p := raids.party_of(nest.id)
	check(not p.is_empty() and int(p["size"]) == size, "At the raid time a party of %d marches (%s)" % [size, p])
	if p.is_empty():
		return
	check(int(raids.timer_of(nest.id)["count"]) == 1, "The next raid is timed")
	check(int(session.cues.played.get(RaidService.HORN, 0)) + int(session.cues.muted.get(RaidService.HORN, 0)) == horns + 1,
			"One horn for one raid")
	check(g.humans_left() == left, "The raiders still count in the garrison")

	# 3. They reach the nest and break an egg; the dragon is left alone.
	var health0 := d.vitals.health.value
	check(await _wait_until(func() -> bool: return raids.party_of(nest.id).get("at_nest", INF) != INF, 90.0),
			"They reach the nest (%s)" % [DebugConsole.execute("raid info")])
	check(await _wait_until(func() -> bool: return int(raids.party_of(nest.id).get("struck", 0)) >= 1, 60.0),
			"They break an egg (%s)" % [raids.party_of(nest.id)])
	check(session.brood.deaths >= 1, "An egg died (%d)" % session.brood.deaths)
	note("message", "\n".join(session.nesting.current_message()))
	check(d.vitals.health.value >= health0 - 0.01, "Eggs first: the dragon by them is not hit")

	# 4. The dragon kills one; the rest go home and fold into the garrison.
	var men := _raiders()
	check(not men.is_empty(), "Raiders are about (%d)" % men.size())
	if not men.is_empty():
		fauna.damage(men[0].id, 1.0e6, -d.net_id)
	# The dragon flies off out of their reach (an idle dragon at the nest is
	# next and would be killed); they break the other egg and go.
	await _put(nest.position.x + 120.0, nest.position.z)
	check(await _wait_until(func() -> bool: return raids.party_of(nest.id).get("home", true), 60.0), "They turn for home")
	note("why", raids.party_of(nest.id).get("why", ""))
	check(not d.vitals.dead, "The dragon lives")
	check(await _wait_until(func() -> bool: return raids.party_of(nest.id).is_empty(), 120.0),
			"The survivors get home (%s)" % [DebugConsole.execute("raid info")])
	check(_raiders().is_empty(), "Nobody is on a raid any more")
	check(g.humans_left() == left - 1, "The garrison is one short (%d of %d)" % [g.humans_left(), left])
	check(not nest.raid_warned, "The raid sign is gone")
	left = g.humans_left()

	# 5. raid off / on.
	note("off", DebugConsole.execute("raid off"))
	check(session.settings.raids == 0.0 and raids.timer_of(nest.id).is_empty(), "raid off: the raids ratio is 0, no castle raids the nest")
	note("now_off", DebugConsole.execute("raid now"))
	check(raids.party_of(nest.id).is_empty(), "No party comes with raids off")
	note("on", DebugConsole.execute("raid on"))
	check(session.settings.raids == 1.0 and raids.timer_of(nest.id).get("castle", &"") == site.id,
			"raid on: the ratio is 1 again and the castle times a raid")
	# A party out when raids go off turns for home.
	await _put(nest.position.x + 2.5, nest.position.z)
	DebugConsole.execute("raid now")
	check(not raids.party_of(nest.id).is_empty(), "A party marches")
	DebugConsole.execute("raid off")
	check(raids.party_of(nest.id).get("home", true), "Raids off: it turns for home (%s)" % raids.party_of(nest.id).get("why", ""))
	DebugConsole.execute("raid on")
	main().session.teleport_local(nest.position + Vector3(3000.0, 200.0, 0.0))
	await wait_physics_frames(5)
	raids.update()
	check(raids.party_of(nest.id).is_empty() and g.humans_left() == left, "Away, the party folds home whole (%d)" % g.humans_left())

	# 6. The castle cleared: no more raids from it.
	fauna.garrisons.empty(site)
	check(g.is_cleared(), "The castle is cleared")
	raids.update()
	var after := raids.timer_of(nest.id)
	check(after.is_empty() or after["castle"] != site.id, "A cleared castle raids no more (%s)" % [after])
	var count := raids.raids
	for day in 6:
		clock.seconds += clock.day_length
		raids.update()
	var by_it: bool = raids.timer_of(nest.id).get("castle", &"") == site.id
	check(not by_it, "Six days on, still no raid timed from it")
	note("raids_after_clear", raids.raids - count)
	note("info_after", DebugConsole.execute("raid info"))

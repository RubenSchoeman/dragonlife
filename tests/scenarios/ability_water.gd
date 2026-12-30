extends AbilityScenario
## Phase 7: water jet, played as a water dragon. A deer in the jet is hurt
## a little (6/s), pushed away along the jet and runs; a berry bush eaten
## bare grows back at once when watered. Recharge: a portion of fish meat
## and a reed (swamp) eaten bare refill the bar.
const TAGS := []

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true

const DRAGON_TYPE := &"water"


func timeout_seconds() -> float:
	return 180.0


func run() -> void:
	var d := dragon()
	var fauna := session().fauna
	var p := player()
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	check(DebugConsole.execute("ability water_jet").contains("water_jet"), "Switch to the water jet")
	fauna.paused = true

	# A deer 12 m ahead, standing still while the jet hits it.
	var deer := fauna.spawn(fauna_def(&"deer"), 1.0, ahead(12.0))
	deer.tired = 1000.0  # it can only walk away by itself
	var lost := await breathe_at(deer, 1.0)
	note("deer_lost_1s", lost)
	check(absf(lost - d.ability.damage_per_second) < 2.0, "A second of water takes about 6 (%.1f)" % lost)
	check(p.last_ability_hit.contains("deer"), "The hit is counted (%s)" % p.last_ability_hit)
	# The push moves it while the sim runs; it only walks (tired), so most
	# of the distance is the push.
	var start := deer.position
	var jet := Vector3(start.x - d.global_position.x, 0.0, start.z - d.global_position.z).normalized()
	fauna.paused = false
	aim_at(CombatRules.centre(deer))
	d.input.ability = true
	await wait_seconds(1.0)
	d.input.ability = false
	var moved := (deer.position - start).dot(jet)
	note("deer_pushed_1s", moved)
	check(moved > deer.def.walk_speed * 1.0 + 3.0, "The jet pushes it away (%.1f m in 1 s, walking %.1f m/s)" % [moved, deer.def.walk_speed])
	check(deer.state == Creature.State.FLEE, "and it runs (%s)" % deer.state_name())
	fauna.remove(deer.id)

	# Watering a bare bush.
	var bush := find_plant(&"forest", &"berry_bush")
	check(not bush.is_empty(), "There is a berry bush in the forest")
	if not bush.is_empty():
		check(await stand_facing(bush["position"], 9.0), "The dragon stands by the bush")
		var h := session().harvest
		h.strip(bush["key"], bush["def"], session().server_seconds())
		check(not h.can_eat(bush["key"], bush["def"], session().server_seconds()), "The bush is bare")
		aim_at(bush["position"] + Vector3.UP * 0.5)
		await breathe(0.5)
		var t := session().server_seconds()
		check(absf(h.left(bush["key"], bush["def"], t) - (bush["def"] as FloraDef).servings) < 0.01, "Water makes it grow back at once")
		check(int(session().abilities.stats.get("plants_watered", 0)) == 1, "counted (%s)" % [session().abilities.stats])
		if not is_headless():
			d.input.ability = true
			await wait_seconds(0.6)
			await look_from_side()
			d.input.ability = false
	note("ability", DebugConsole.execute("ability"))
	# Recharge from its own foods.
	await check_recharge(&"fish_meat", &"swamp", &"reed")

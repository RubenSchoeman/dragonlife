extends AbilityScenario
## Phase 31 task a3: hybrids. A fire dragon with a water mate lays an egg;
## the young is a fire + water hybrid: grown to a juvenile it has steam
## breath, and it looks unlike a pure dragon of its body. The player made a
## steam dragon (console `hybrid fire water`) breathes steam: a deer it hits
## is scalded (burns). As a magma dragon (`hybrid earth fire`) its shot sets
## a deer burning where it hits (shots carry their effect now). As a mud
## dragon its shot slows a goat. `hybrid fire` makes it pure again.
const TAGS := []

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true

const DRAGON_TYPE := &"fire"


func timeout_seconds() -> float:
	return 240.0


func run() -> void:
	var d := dragon()
	var s := session()
	var fauna := s.fauna
	check(await wait_for_landing(60.0), "The dragon lands")
	var said := DebugConsole.execute("nest spot")
	check(said.begins_with("Moved to"), "nest spot finds hot open land (%s)" % said)
	check(await wait_for_landing(60.0), "The dragon stands there")
	d.input.nest = true
	await wait_seconds(NestService.HOLD_SECONDS + 0.4)
	d.input.nest = false
	await wait_physics_frames(3)
	var nest := s.nesting.nest_of(d.player_name)
	check(nest != null, "A nest is built")
	if nest == null:
		return

	# A hybrid young: fire + water is steam.
	nest.mate = {"species": "water", "elements": ["water"], "health": -1.0, "seed": 5, "cell": [], "since_day": 0.0, "health_at": 0.0}
	DebugConsole.execute("young lay")
	await wait_physics_frames(3)
	var young := s.brood.of_nest(nest.id)
	check(young.size() == 1, "An egg is laid")
	if young.is_empty():
		return
	var y := young[0]
	DebugConsole.execute("young age 3.5")
	await wait_physics_frames(3)
	check(not y.dragon.is_egg() and y.dragon.stage.ability > 0.0, "It grows to a stage with an ability (%s)" % y.dragon.stage.id)
	check(y.dragon.is_hybrid() and y.dragon.ability != null and y.dragon.ability.id == &"steam_breath",
			"The fire + water young breathes steam (%s)" % (y.dragon.ability.id if y.dragon.ability != null else &"none"))
	var pure := GrowthRules.grown_def(y.dragon.species, y.dragon.stage)
	check(y.dragon.def.color_body != pure.color_body, "It looks unlike a pure %s dragon" % y.dragon.species.id)
	if not is_headless():
		await _shot_of("steam_young", y.dragon)

	# The player as a steam dragon scalds a deer.
	fauna.paused = true
	said = DebugConsole.execute("hybrid fire water")
	check(said.contains("Steam") and d.ability.id == &"steam_breath", "`hybrid fire water`: a steam dragon (%s)" % said)
	var deer := fauna.spawn(fauna_def(&"deer"), 1.0, ahead(7.0))
	d.vitals.energy.fill()
	var lost := await breathe_at(deer, 1.0)
	check(lost > 0.0, "Steam hurts the deer (%.1f)" % lost)
	check(deer.effects.burn_left > 0.0 or fauna.sim.get_creature(deer.id) == null, "and scalds it (burning %.1f s)" % deer.effects.burn_left)
	fauna.remove(deer.id)
	if not is_headless():
		await _shot_of("steam_player", d)

	# A magma dragon's shot sets a deer burning.
	said = DebugConsole.execute("hybrid earth fire")
	check(d.ability.id == &"magma_spit", "`hybrid earth fire`: magma spit (%s)" % said)
	deer = fauna.spawn(fauna_def(&"deer"), 1.0, ahead(14.0))
	d.vitals.energy.fill()
	await wait_seconds(1.0)  # the aim settles (as for the mud shot below)
	aim_at(CombatRules.centre(deer))
	await _shoot_and_wait()
	var gone := fauna.sim.get_creature(deer.id) == null
	check(gone or deer.effects.burn_left > 0.0, "The magma shot sets the deer burning (%.1f s)" % (0.0 if gone else deer.effects.burn_left))
	if not gone:
		fauna.remove(deer.id)

	# A mud dragon's shot slows a goat.
	said = DebugConsole.execute("hybrid earth water")
	check(d.ability.id == &"mud_spit", "`hybrid earth water`: mud spit (%s)" % said)
	var goat := fauna.spawn(fauna_def(&"goat"), 1.0, ahead(14.0))
	d.vitals.energy.fill()
	await wait_seconds(1.0)
	aim_at(CombatRules.centre(goat))
	await _shoot_and_wait()
	gone = fauna.sim.get_creature(goat.id) == null
	check(gone or goat.effects.slow_left > 0.0, "The mud shot slows the goat (%.1f s)" % (0.0 if gone else goat.effects.slow_left))
	if not gone:
		fauna.remove(goat.id)

	if not is_headless():
		for pair: Array in [["fire", "ice"], ["ice", "water"], ["earth", "ice"], ["earth", "fire"]]:
			DebugConsole.execute("hybrid %s %s" % pair)
			await wait_physics_frames(4)
			await _shot_of("look_%s_%s" % pair, d)
	said = DebugConsole.execute("hybrid fire")
	check(not d.is_hybrid() and d.ability.id == &"fire_breath", "`hybrid fire`: pure fire again (%s)" % said)
	fauna.paused = false


func _shoot_and_wait() -> void:
	var d := dragon()
	var abilities := session().abilities
	var landings := abilities.landings
	d.input.ability = true
	await wait_physics_frames(2)
	d.input.ability = false
	var waited := 0.0
	while abilities.landings == landings and not abilities.projectiles.is_empty() and waited < 6.0:
		await wait_physics_frames(6)
		waited += 0.1
	await wait_physics_frames(2)


## A side shot of dragon `x` from 8 m.
func _shot_of(label: String, x: Dragon) -> void:
	var cam := camera()
	var at := x.global_position + Vector3.UP * 1.5
	cam.global_position = at + Vector3(6.0, 2.0, 6.0)
	cam.look_at(at)
	await wait_physics_frames(6)

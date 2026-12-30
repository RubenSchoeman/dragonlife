extends AbilityScenario
## Phase 7: frost breath, played as an ice dragon. A deer in the frost is
## hurt (12/s), slowed to 30 % for 5 s and runs; a corpse frozen does not
## rot for 10 minutes. Recharge: a portion of goat meat and a frost berry
## bush (snow) eaten bare refill the bar.
const TAGS := []

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true

const DRAGON_TYPE := &"ice"


func timeout_seconds() -> float:
	return 180.0


func run() -> void:
	var d := dragon()
	var fauna := session().fauna
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	check(DebugConsole.execute("ability frost_breath").contains("frost_breath"), "Switch to frost breath")
	fauna.paused = true

	var deer := fauna.spawn(fauna_def(&"deer"), 1.0, ahead(8.0))
	var lost := await breathe_at(deer, 1.0)
	note("deer_lost_1s", lost)
	check(absf(lost - d.ability.damage_per_second) < 3.0, "A second of frost takes about 12 (%.1f)" % lost)
	check(deer.effects.is_slowed() and absf(deer.effects.speed_factor() - 0.3) < 0.001, "The deer is slowed to 30 %")
	check(CreatureState.capture(deer).effects & StatusEffects.SLOWED, "Clients are told it is slowed")
	fauna.paused = false
	await wait_seconds(1.5)
	note("deer_speed", deer.speed)
	check(deer.state == Creature.State.FLEE, "It runs (%s)" % deer.state_name())
	check(deer.speed <= deer.def.run_speed * 0.3 + 0.1, "but slowly (%.1f m/s, runs %.1f)" % [deer.speed, deer.def.run_speed])
	if not is_headless():
		await look_from_side()
	await wait_seconds(4.0)
	check(not deer.effects.is_slowed(), "After 5 s it thaws")
	await wait_seconds(1.0)
	check(deer.speed > deer.def.run_speed * 0.3 + 0.5, "and runs at full speed again (%.1f m/s)" % deer.speed)
	fauna.remove(deer.id)

	# Freezing a corpse.
	fauna.paused = true
	var corpse := fauna.make_corpse(fauna_def(&"deer"), 1.0, ahead(7.0))
	corpse.rot_at = world().clock.seconds + 2.0  # would rot in 2 s
	var rot_at := corpse.rot_at
	aim_at(corpse.position + Vector3.UP * 0.3)
	await breathe(0.5)
	var now := world().clock.seconds
	check(corpse.is_frozen(now), "Frost freezes a corpse")
	note("rot_put_off", corpse.rot_at - rot_at)
	check(corpse.rot_at - rot_at > d.ability.corpse_seconds - 5.0, "It rots %.0f s later" % (corpse.rot_at - rot_at))
	check(corpse.shown == 2, "and looks frozen")
	if not is_headless():
		await look_from_side()
	await wait_seconds(3.0)
	session().fauna.rot_items()
	check(world().items.items.has(corpse.id), "It is still there once its rot time has passed")
	session().remove_food(corpse.id)
	fauna.paused = false
	note("ability", DebugConsole.execute("ability"))
	# Recharge from its own foods.
	await check_recharge(&"goat_meat", &"snow", &"frost_berry_bush")

extends AbilityScenario
## Phase 10 task 5: eggs, incubation and young. A fire adult builds a full
## nest and wins a mate (console `court accept`, `mate settle`). Without a
## mate it could not lay; now holding the nest key at the nest lays an egg
## (a share of its food), a second, and a third is refused (the clutch is
## full). The eggs are NPC dragons of the nest it cannot hurt, a fire
## breath warms them; with the player away the mate sits on them and keeps
## them warm. An egg left alone and cold dies. An egg hatches; the
## hatchling eats the lizard meat the mate brought but not fish, starves
## without food, follows its parent as a juvenile, is saved with the nest
## and comes back when taken out of the game; the nest cannot be given up
## while it holds young. Grown to an adolescent it leaves the nest.
const TAGS := []

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true

const DRAGON_TYPE := &"fire"


func timeout_seconds() -> float:
	return 400.0


func run() -> void:
	var d := dragon()
	var s := session()
	var nesting := s.nesting
	var brood := s.brood
	check(await wait_for_landing(60.0), "The dragon lands")
	var said := DebugConsole.execute("nest spot")
	check(said.begins_with("Moved to"), "nest spot finds hot open land (%s)" % said)
	check(await wait_for_landing(60.0), "The dragon stands there")
	await _hold_nest_key()
	var nest := nesting.nest_of(d.player_name)
	check(nest != null, "A nest is built")
	if nest == null:
		return
	for m: String in ["dry_grass 9", "horn 2", "stick 2"]:
		DebugConsole.execute("nest give " + m)
	note("nest_worth", nest.worth())

	# No mate: no egg.
	await _hold_nest_key()
	check(nest.young.is_empty() and brood.last_refusal.contains("mate"), "Without a mate no egg is laid (%s)" % brood.last_refusal)
	check("\n".join(nesting.current_message()).contains("mate"), "The player is told (%s)" % "\n".join(nesting.current_message()))

	# A mate.
	var adult := GrowthRules.adult(GrowthRules.stages())
	var w := s.wild.spawn_at(DragonDef.load_by_id(&"fire"), adult, d.global_position + Vector3(0.0, 0.0, 25.0))
	w.brain.hunger = 0.0
	w.brain.thirst = 0.0
	w.brain.hours_to_patrol = 1000.0
	await _until(func() -> bool: return w.brain.state == WildBrain.State.WARN, 3.0)
	DebugConsole.execute("court accept")
	DebugConsole.execute("mate settle")
	var g := s.mates.mate_of(d.player_name)
	check(g != null and nest.has_mate(), "The player has a mate at the nest")
	if g == null:
		return

	# Laying: two eggs, then the clutch is full.
	var food_before := d.vitals.food.value
	_go(nest.position)
	await wait_for_landing(10.0)
	await _hold_nest_key()
	check(nest.young.size() == 1 and brood.laid == 1, "Holding the nest key at the nest lays an egg (%s)" % brood.last_refusal)
	check("\n".join(nesting.current_message()).contains("lay an egg"), "The player is told (%s)" % "\n".join(nesting.current_message()))
	check(d.vitals.food.value < food_before - d.vitals.food.max_value * BroodRules.LAY_FOOD * 0.9, "It costs food (%.0f -> %.0f)" % [food_before, d.vitals.food.value])
	DebugConsole.execute("food 100")
	await _hold_nest_key()
	check(nest.young.size() == 2 and nest.clutch_laid == 2, "A second egg in the clutch")
	await _hold_nest_key()
	check(nest.young.size() == 2 and brood.last_refusal.contains("next clutch"), "A third is refused (%s)" % brood.last_refusal)
	var eggs := brood.of_nest(nest.id)
	check(eggs.size() == 2, "Both eggs are in the game")
	if eggs.size() < 2:
		return
	var egg := eggs[0].dragon
	check(egg.is_egg() and egg.owner_peer == 0 and s.npc_of(egg).kind == NpcDragon.KIND_YOUNG, "An egg is an NPC dragon of the nest")
	check(Territories.flat(egg.global_position, nest.position) < 1.0, "lying in the nest (%.1f m)" % Territories.flat(egg.global_position, nest.position))
	check(not s.combat.can_hurt(d, egg) and not s.combat.can_hurt(g.dragon, egg), "Neither its player nor the mate can hurt it")
	check(s.combat.hurt_dragon(egg, 50.0, d) == 0.0, "A strike of its player does nothing")
	check(brood.breath_warms(egg, d) and eggs[0].breathed, "A fire breath warms a fire egg")
	check(nesting.status(nest)[nesting.status(nest).size() - 1].contains("clutch is due") and "\n".join(nesting.status(nest)).contains("2 eggs"),
			"The nest report shows the eggs and the next clutch")
	check(DebugConsole.execute("young").contains("warmth"), "`young` shows them")

	# The player away: the mate sits on the eggs.
	_go(nest.position + Vector3(40.0, 0.0, 0.0))
	await wait_for_landing(20.0)
	check(await _until(func() -> bool: return g.brain.brood and g.brain.state == MotherBrain.State.GUARD \
			and g.dragon.global_position.distance_to(egg.global_position) <= BroodRules.WARM_RANGE, 40.0),
			"With the player away the mate sits on the eggs (%s, %.1f m)" % [g.brain.state_name(), g.dragon.global_position.distance_to(egg.global_position)])
	if not is_headless():
		await _shot("eggs", g.dragon, egg)
	DebugConsole.execute("young cold")
	await wait_physics_frames(2)
	check("\n".join(nesting.current_message()).contains("cold"), "A cooling egg is told of (%s)" % "\n".join(nesting.current_message()))
	check(main().session.cues.count(&"egg_cold") >= 1, "with a warning sound")
	var w0 := float(nest.young[0]["warmth"])
	await wait_seconds(2.0)
	check(float(nest.young[0]["warmth"]) > w0, "Under the mate it warms again (%.3f -> %.3f)" % [w0, float(nest.young[0]["warmth"])])

	# Alone, an egg goes cold and dies: the mate flies out for food.
	DebugConsole.execute("mate fetch")
	check(await _until(func() -> bool: return g.dragon.global_position.distance_to(nest.position) > BroodRules.WARM_RANGE + 2.0, 20.0), "The mate flies out")
	var cold_id := int(nest.young[1]["id"])
	nest.young[1]["warmth"] = 0.01
	check(await _until(func() -> bool: return brood.deaths == 1, 10.0), "An egg left alone goes cold and dies")
	check(nest.young.size() == 1 and nest.young_by_id(cold_id).is_empty(), "It is gone from the nest's record")
	check("\n".join(nesting.current_message()).contains("went cold"), "The player is told (%s)" % "\n".join(nesting.current_message()))
	nest.young[0]["warmth"] = 1.0
	check(await _until(func() -> bool: return g.deliveries > 0, 90.0), "The mate brings food (%s)" % g.brain.state_name())

	# Hatching.
	DebugConsole.execute("young age 0.1")
	await wait_physics_frames(2)
	var y := brood.of_nest(nest.id)[0]
	var young := y.dragon
	check(brood.hatched == 1 and young.stage.id == &"hatchling", "The egg hatches (%s)" % young.stage.id)
	check("\n".join(nesting.current_message()).contains("hatched"), "The player is told (%s)" % "\n".join(nesting.current_message()))
	check(young.net_id == egg.net_id, "the same dragon")
	check(brood.needs_of(nest)["eaters"] == 1, "The mate now has a young one to feed")

	# It eats lizard meat lying in the nest, not fish.
	var fish := s.add_item(FoodItem.new(0, FoodDef.load_by_id(&"fish_meat"), _ground(nest.position + Vector3(0.0, 0.0, -1.2))))
	DebugConsole.execute("young hungry")
	check(await _until(func() -> bool: return y.eaten > 0.0, 20.0), "Hungry, the hatchling eats the mate's food (%s)" % y.brain.state_name())
	check(await _until(func() -> bool: return y.brain.hunger < BroodRules.HUNGRY_AT, 20.0), "and is fed (hunger %.2f)" % y.brain.hunger)
	check(s.world.items.items.has(fish.id) and is_equal_approx(fish.left, 1.0), "It leaves the fish alone")
	note("hatchling_ate", y.eaten)
	if not is_headless():
		_go(nest.position + Vector3(6.0, 0.0, 0.0))
		await wait_for_landing(10.0)
		await _shot("hatchling", d, young)

	# Starving hurts it.
	s.remove_food(fish.id)
	for item: FoodItem in s.world.items.items.values():
		if item.is_food() and Territories.flat(item.position, nest.position) < 10.0:
			s.remove_food(item.id)
	DebugConsole.execute("young hungry")
	var h0 := young.vitals.health.value
	await wait_seconds(2.0)
	check(young.vitals.health.value < h0, "Starving, it loses health (%.2f -> %.2f)" % [h0, young.vitals.health.value])
	y.brain.hunger = 0.0

	# A juvenile follows its parent.
	DebugConsole.execute("young age 2.0")
	await wait_physics_frames(2)
	check(young.stage.id == &"juvenile", "It grows to a juvenile")
	var away := _ground(nest.position + Vector3(25.0, 0.0, 0.0))
	_go(away)
	await wait_for_landing(10.0)
	check(await _until(func() -> bool: return y.brain.state == YoungBrain.State.FOLLOW and Territories.flat(young.global_position, d.global_position) < YoungBrain.FOLLOW_DISTANCE + 2.0, 30.0),
			"It follows its parent (%s, %.1f m)" % [y.brain.state_name(), Territories.flat(young.global_position, d.global_position)])

	# Saved with the nest; out of the game and back.
	brood.store()
	var saved: Variant = JSON.parse_string(JSON.stringify(nesting.to_save()))
	var back := BuiltNest.from_dict((saved["nests"] as Array)[0])
	check(back.young.size() == 1 and float(back.young[0]["age"]) >= 2.0, "The saved nest holds its young (%s)" % str(back.young))
	brood.clear()
	check(brood.young.is_empty() and nest.young.size() == 1, "Taken out of the game, the record stays")
	check(await _until(func() -> bool: return not brood.of_nest(nest.id).is_empty(), 2.0), "With its player near it comes back")
	y = brood.of_nest(nest.id)[0]
	young = y.dragon
	check(young.stage.id == &"juvenile", "as a juvenile")

	# The nest cannot be given up while it holds young.
	var built := nesting.built
	nesting.try_build(player().peer_id)
	check(nesting.built == built and nesting.nest_of(d.player_name) == nest and nesting.last_refusal.contains("cannot give it up"),
			"Building elsewhere does not give up a nest with young (%s)" % nesting.last_refusal)

	# Grown, it leaves.
	DebugConsole.execute("young age 5.0")
	await wait_physics_frames(2)
	check(brood.grown == 1 and nest.young.is_empty() and nest.raised == 1, "Grown to an adolescent it leaves the nest (%d raised)" % nest.raised)
	check("\n".join(nesting.current_message()).contains("grown"), "The player is told (%s)" % "\n".join(nesting.current_message()))
	check(await _until(func() -> bool: return brood.young.is_empty(), BroodService.LEAVE_SECONDS + 5.0), "It flies off and is gone")
	check("\n".join(nesting.status(nest)).contains("raised here: 1"), "The nest report counts it")


## Holds the nest key long enough to build or lay, then lets go.
func _hold_nest_key() -> void:
	var d := dragon()
	d.input.nest = true
	await wait_seconds(NestService.HOLD_SECONDS + 0.4)
	d.input.nest = false
	await wait_physics_frames(3)


## Puts the player's dragon just over the ground at `at`.
func _go(at: Vector3) -> void:
	var h := maxf(world().shape.height_at(at.x, at.z), TerrainShape.SEA_LEVEL)
	session().teleport_local(Vector3(at.x, h + 1.5, at.z))


func _ground(at: Vector3) -> Vector3:
	return Vector3(at.x, world().shape.height_at(at.x, at.z), at.z)


func _until(done: Callable, seconds: float) -> bool:
	var deadline := game_msec() + int(seconds * 1000.0)
	while game_msec() < deadline:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()


## A picture of two dragons (or a dragon and an egg) from the side, a
## little above.
func _shot(label: String, a_dragon: Dragon, b_dragon: Dragon) -> void:
	var a := a_dragon.global_position
	var b := b_dragon.global_position
	var mid := (a + b) * 0.5
	var along := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var across := Vector3(-along.z, 0.0, along.x).normalized() if along.length() > 0.1 else Vector3.RIGHT
	var cam := camera()
	cam.global_position = mid + across * 9.0 + Vector3.UP * 4.0
	cam.look_at(mid + Vector3.UP * 0.8)
	await wait_seconds(0.4)
	dragon()

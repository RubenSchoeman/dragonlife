extends AbilityScenario
## Phase 10 task 7: a family raised in play, at time scale 6 (the balance of
## incubation and feeding seen in practice; 3 while it is fed). A fire adult builds a full
## nest and wins a mate, lays an egg with the nest key and stays by it: the
## egg keeps warm and hatches at its own pace. The player goes off; the
## mate brings food and the hatchling, eating it, never starves over eight
## in-game hours. Then the player dies and lives on as the hatchling: the
## mate is its parent now ("parent_of" in its record), and when the player
## is grown (console `grow adult`) the parent leaves the nest, which stays
## the player's, and the player may court again.
const TAGS := []

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true

const DRAGON_TYPE := &"fire"
## Time runs this much faster than normal while the egg is watched, and
## while the hatchling is fed (the mate's trips take real seconds: more
## would starve the young only because of the speed-up).
const TIME_SCALE := 6.0
const FEED_TIME_SCALE := 3.0


func timeout_seconds() -> float:
	return 300.0


func run() -> void:
	var d := dragon()
	var s := session()
	var nesting := s.nesting
	var brood := s.brood
	var me := player()
	check(await wait_for_landing(60.0), "The dragon lands")
	check(DebugConsole.execute("nest spot").begins_with("Moved to"), "nest spot finds a place")
	check(await wait_for_landing(60.0), "The dragon stands there")
	await _hold_nest_key()
	var nest := nesting.nest_of(d.player_name)
	check(nest != null, "A nest is built")
	if nest == null:
		return
	for m: String in ["dry_grass 9", "horn 2", "stick 2"]:
		DebugConsole.execute("nest give " + m)
	var w := s.wild.spawn_at(DragonDef.load_by_id(&"fire"), GrowthRules.adult(GrowthRules.stages()), d.global_position + Vector3(0.0, 0.0, 25.0))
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

	# An egg, kept warm by its parent, hatches in its own time.
	d.vitals.food.set_value(d.vitals.food.max_value)
	await _hold_nest_key()
	check(nest.young.size() == 1, "Holding the nest key at the nest lays an egg (%s)" % brood.last_refusal)
	if nest.young.is_empty():
		return
	world().clock.time_scale = TIME_SCALE
	var rec: Dictionary = nest.young[0]
	var coldest := 1.0
	var hatch_seconds := GrowthRules.seconds_until(0.0, GrowthRules.by_id(&"hatchling").from_day, TIME_SCALE, s.settings.growth_speed, world().clock.day_length)
	note("hatch_seconds", hatch_seconds)
	var t0 := game_msec()
	while brood.hatched == 0 and game_msec() - t0 < int((hatch_seconds + 10.0) * 1000.0):
		coldest = minf(coldest, float(rec.get("warmth", 1.0)))
		await get_tree().physics_frame
	check(brood.hatched == 1, "The egg hatches after about %.0f s at time scale %.0f (%.0f s)" % [hatch_seconds, TIME_SCALE, (game_msec() - t0) / 1000.0])
	check(coldest > 0.9, "With its parent by it the egg never cooled (coldest %.2f)" % coldest)
	var kids := brood.of_nest(nest.id)
	if kids.is_empty():
		return
	var y := kids[0]

	# The parent goes off; the mate feeds the hatchling for eight hours.
	_go(nest.position + Vector3(30.0, 0.0, 0.0))
	await wait_for_landing(20.0)
	world().clock.time_scale = FEED_TIME_SCALE
	var start_hour := world().clock.seconds / world().clock.day_length * 24.0
	var hungriest := 0.0
	while world().clock.seconds / world().clock.day_length * 24.0 - start_hour < 8.0 and not y.dragon.vitals.dead:
		hungriest = maxf(hungriest, y.brain.hunger)
		await get_tree().physics_frame
	note("hatchling", {"hungriest": hungriest, "eaten": y.eaten, "deliveries": g.deliveries})
	check(not y.dragon.vitals.dead and brood.deaths == 0, "The hatchling lives through eight hours with its parent away")
	check(g.deliveries >= 1 and y.eaten > 0.0, "The mate brought food and it ate (%d deliveries, %.0f eaten)" % [g.deliveries, y.eaten])
	check(hungriest < 1.0, "It never starved (hungriest %.2f)" % hungriest)
	world().clock.time_scale = 1.0

	# Lives on as the hatchling: the mate is its parent.
	DebugConsole.execute("kill")
	check(await _until(func() -> bool: return not d.vitals.dead, Session.RESPAWN_SECONDS + 3.0), "The player dies and comes back")
	await wait_physics_frames(2)
	check(d.stage.id == &"hatchling" and me.generation == 2, "as its hatchling, generation 2 (%s, %d)" % [d.stage.id, me.generation])
	check(str(nest.mate.get("parent_of", "")) == d.player_name, "The mate is its parent now (%s)" % str(nest.mate))
	var saved := BuiltNest.from_dict(JSON.parse_string(JSON.stringify(nest.to_dict())))
	check(str(saved.mate.get("parent_of", "")) == d.player_name, "and the save keeps that")
	await wait_seconds(1.0)
	check(nest.has_mate() and s.mates.mate_of(d.player_name) != null, "While the player is young its parent stays")

	# Grown, its parent leaves the nest to it.
	DebugConsole.execute("grow adult")
	check(await _until(func() -> bool: return not nest.has_mate(), 3.0), "Grown up, the parent leaves the nest")
	check(await _until(func() -> bool: return s.mates.mate_of(d.player_name) == null, 2.0), "and the game")
	check(s.mates.deaths == 0, "It was not killed")
	check(nesting.nest_of(d.player_name) == nest, "The nest stays the player's")
	var said := "\n".join(nesting.current_message())
	check(said.contains("parent leaves") and said.contains("court a mate of your own"), "The HUD says so (%s)" % said)
	check(not s.mates.has_mate(me), "The player may court again")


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


func _until(done: Callable, seconds: float) -> bool:
	var deadline := game_msec() + int(seconds * 1000.0)
	while game_msec() < deadline:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()

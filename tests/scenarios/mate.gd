extends AbilityScenario
## Phase 10 task 4: the mate. A fire adult builds a nest and wins a wild
## fire adult (console `court accept`); it follows the player home and
## settles at the nest as its mate: the wild dragon is gone and a guardian
## stands at its post. It drives off a wolf and fights a strange dragon at
## the nest, never minds its player (who cannot hurt it either), fetches
## food when asked, and other wild dragons take no notice of the player's
## displays. It is in the nest's record (saved), comes back when taken out
## of the game, moves with a new nest, and when killed is gone from the
## record and the player may court again. Screenshot: guard.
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
	var mates := s.mates
	check(await wait_for_landing(60.0), "The dragon lands")
	var said := DebugConsole.execute("nest spot")
	check(said.begins_with("Moved to"), "nest spot finds hot open land (%s)" % said)
	check(await wait_for_landing(60.0), "The dragon stands there")
	d.input.nest = true
	await wait_seconds(NestService.HOLD_SECONDS + 0.4)
	d.input.nest = false
	await wait_physics_frames(3)
	var nest := nesting.nest_of(d.player_name)
	check(nest != null, "A nest is built")
	if nest == null:
		return
	for m: String in ["dry_grass 9", "horn 2", "stick 2"]:
		DebugConsole.execute("nest give " + m)
	check(not nest.has_mate() and DebugConsole.execute("mate").contains("no mate"), "No mate yet")

	# A wild fire adult 120 m off accepts the player and follows it home.
	var meet := _dry_land(nest.position, 120.0)
	_go(meet)
	check(await wait_for_landing(30.0), "The player lands 120 m from home")
	var adult := GrowthRules.adult(GrowthRules.stages())
	var w := s.wild.spawn_at(DragonDef.load_by_id(&"fire"), adult, d.global_position + Vector3(0.0, 0.0, 25.0))
	_quiet(w.brain)
	var wild_id := w.dragon.net_id
	check(await _until(func() -> bool: return w.brain.state == WildBrain.State.WARN, 3.0), "A wild fire adult warns the player (%s)" % w.brain.state_name())
	DebugConsole.execute("court call")
	await wait_physics_frames(3)
	DebugConsole.execute("court accept")
	check(w.brain.mate == d.net_id and w.brain.state == WildBrain.State.FOLLOW, "It accepts the player (%s)" % w.brain.state_name())
	check(mates.has_mate(player()), "The player has a mate (following)")
	_go(nest.position + Vector3(3.0, 0.0, 0.0))
	await wait_for_landing(30.0)
	var t0 := game_msec()
	check(await _until(func() -> bool: return mates.mate_of(d.player_name) != null, 90.0), "It follows the player home and settles (%s)" % w.brain.state_name())
	note("settle_seconds", (game_msec() - t0) / 1000.0)
	var g := mates.mate_of(d.player_name)
	if g == null:
		return
	var md := g.dragon
	check(not s.wild.wild.has(wild_id) and not s.dragons.has(wild_id), "The wild dragon is gone from the wild")
	check(nest.has_mate() and nest.mate.get("species", "") == "fire", "The nest's record has its mate (%s)" % str(nest.mate))
	check("\n".join(nesting.current_message()).contains("settles"), "The player is told (%s)" % "\n".join(nesting.current_message()))
	check(md.owner_peer == 0 and s.npc_of(md).kind == NpcDragon.KIND_MATE, "It is nobody's dragon, a mate")
	check(await _until(func() -> bool: return g.brain.state == MotherBrain.State.GUARD, 60.0), "It guards the nest (%s)" % g.brain.state_name())
	check(Territories.flat(md.global_position, nest.position) < MotherBrain.POST_DISTANCE + 2.0, "beside it (%.1f m)" % Territories.flat(md.global_position, nest.position))
	check(DebugConsole.execute("mate").contains("mate of"), "`mate` shows it")
	check("\n".join(nesting.status(nest)).contains("Your mate guards it"), "and the nest report names it")
	if not is_headless():
		await _shot("guard", md)

	# Its player and it cannot hurt each other; it never minds its player.
	check(not s.combat.can_hurt(d, md) and not s.combat.can_hurt(md, d), "Its player and it cannot hurt each other")
	check(s.combat.hurt_dragon(md, 20.0, d) == 0.0, "A strike of its player does nothing")
	var minded := false
	t0 = game_msec()
	while game_msec() - t0 < 2000:
		await get_tree().physics_frame
		minded = minded or g.foe_id == d.net_id
	check(not minded and d.vitals.health.value >= d.vitals.health.max_value - 0.01, "It never minds its player")

	# A wolf at the nest is driven off.
	var wolf := s.fauna.spawn(fauna_def(&"wolf"), 1.0, _ground(nest.position + Vector3(15.0, 0.0, 10.0)))
	var wolf_id := wolf.id
	check(await _until(func() -> bool: return g.threat_id == wolf_id or s.fauna.sim.get_creature(wolf_id) == null, 3.0), "It sees the wolf at the nest")
	check(await _until(func() -> bool:
		var c := s.fauna.sim.get_creature(wolf_id)
		return c == null or g.npc.claws > 0 or Territories.flat(c.position, nest.position) > GuardianService.GUARD_RANGE, 30.0), "and goes for it (%d claw strikes)" % g.npc.claws)
	if s.fauna.sim.get_creature(wolf_id) != null:
		s.fauna.remove(wolf_id)
	check(await _until(func() -> bool: return g.brain.state == MotherBrain.State.GUARD, 60.0), "then guards again (%s)" % g.brain.state_name())

	# A strange dragon at the nest is fought.
	var stranger := s.add_npc_dragon(DragonDef.load_by_id(&"earth"), "Stranger", _ground(nest.position + Vector3(-12.0, 0.0, 6.0)), 0.0, adult, NpcDragon.KIND_STILL)
	var full := stranger.vitals.health.max_value
	check(await _until(func() -> bool: return g.brain.state == MotherBrain.State.FIGHT and g.brain.foe == stranger.net_id, 3.0), "It fights a strange dragon at the nest (%s)" % g.brain.state_name())
	check(await _until(func() -> bool: return stranger.vitals.health.value < full, 20.0), "and hurts it (%.0f / %.0f)" % [stranger.vitals.health.value, full])
	s.remove_npc_dragon(stranger.net_id)
	check(await _until(func() -> bool: return g.brain.state == MotherBrain.State.GUARD, 60.0), "Gone, it guards again (%s)" % g.brain.state_name())

	# It fetches food (asked: there are no young yet).
	DebugConsole.execute("mate fetch")
	check(await _until(func() -> bool: return g.deliveries > 0, 90.0), "It fetches food and puts it in the nest (%s)" % g.brain.state_name())
	var food := world().items.nearest(nest.position, GuardianService.FOOD_RANGE + 2.0, FoodItems.FOOD)
	check(food != null and food.def.id == d.species.mother_food, "The food lies at the nest (%s)" % (food.def.id if food != null else &"none"))

	# Other wild dragons take no notice of its player's mating calls.
	_go(meet)
	await wait_for_landing(30.0)
	var other := s.wild.spawn_at(DragonDef.load_by_id(&"fire"), adult, d.global_position + Vector3(0.0, 0.0, 25.0))
	_quiet(other.brain)
	check(await _until(func() -> bool: return other.brain.state == WildBrain.State.WARN, 3.0), "Another wild fire adult warns the player")
	await _display(other.dragon)
	check(other.brain.state != WildBrain.State.COURTED and other.brain.interest == 0.0, "It takes no notice of a mating call (%s)" % other.brain.state_name())
	check("\n".join(nesting.current_message()).contains("mate already"), "The player is told (%s)" % "\n".join(nesting.current_message()))

	# Saved with the nest; out of the game and back.
	md.vitals.health.set_value(md.vitals.health.max_value * 0.6)
	mates.store()
	var saved: Variant = JSON.parse_string(JSON.stringify(nesting.to_save()))
	var back := BuiltNest.from_dict((saved["nests"] as Array)[0])
	check(back.has_mate() and absf(float(back.mate["health"]) - md.vitals.health.max_value * 0.6) < 0.1, "The saved nest holds its mate and its health (%s)" % str(back.mate))
	mates.clear()
	check(mates.mate_of(d.player_name) == null and nest.has_mate(), "Taken out of the game, the record stays")
	check(await _until(func() -> bool: return mates.mate_of(d.player_name) != null, 2.0), "With its player near it comes back")
	g = mates.mate_of(d.player_name)
	md = g.dragon
	check(absf(md.vitals.health.value - md.vitals.health.max_value * 0.6) < 0.5, "with its health (%.0f)" % md.vitals.health.value)

	# A new nest: the mate moves there.
	var old_pos := nest.position
	var moved := nesting.add(d.player_name, d.species.id, _ground(old_pos + Vector3(40.0, 0.0, 0.0)), 0.0, nest.quality)
	check(moved.has_mate(), "The new nest has the mate")
	check(await _until(func() -> bool: return g.nest_id == moved.id and Territories.flat(g.brain.nest, moved.position) < 0.1, 2.0), "The mate's nest is the new one")
	check(await _until(func() -> bool: return g.brain.state == MotherBrain.State.GUARD and Territories.flat(md.global_position, moved.position) < MotherBrain.POST_DISTANCE + 2.0, 60.0),
			"It goes there and guards it (%s, %.0f m)" % [g.brain.state_name(), Territories.flat(md.global_position, moved.position)])
	nest = moved

	# Killed: gone, and the player may court again.
	g.npc.hurt(md.vitals.health.max_value * 2.0, 0)
	check(await _until(func() -> bool: return mates.mate_of(d.player_name) == null, 2.0), "Killed, the mate is gone")
	check(mates.deaths == 1 and not nest.has_mate(), "and gone from the nest's record")
	check("\n".join(nesting.current_message()).contains("killed"), "The player is told (%s)" % "\n".join(nesting.current_message()))
	await wait_seconds(Dragon.DISPLAY_ANIM + Dragon.DISPLAY_REST + 0.2)
	if other.brain.state != WildBrain.State.WARN:
		other.brain.state = WildBrain.State.REST
		await _until(func() -> bool: return other.brain.state == WildBrain.State.WARN, 3.0)
	await _display(other.dragon)
	check(other.brain.state == WildBrain.State.COURTED and other.brain.interest > 0.0, "Now a mating call courts again (%s, %.2f)" % [other.brain.state_name(), other.brain.interest])
	s.wild.clear()


## A mating call to `to` (as from the radial menu on T).
func _display(to: Dragon) -> void:
	var t := main().session.targeting
	t.set_target(Targeting.BODY, to.net_id)
	t.emote(EmoteRules.MATING_CALL)
	await wait_physics_frames(8)


func _quiet(b: WildBrain) -> void:
	b.hunger = 0.0
	b.thirst = 0.0
	b.hours_to_patrol = 1000.0


## Puts the player's dragon just over the ground (or the water) at `at`.
func _go(at: Vector3) -> void:
	var h := maxf(world().shape.height_at(at.x, at.z), TerrainShape.SEA_LEVEL)
	session().teleport_local(Vector3(at.x, h + 1.5, at.z))


## A point on dry, fairly level land about `dist` m from `from`.
func _dry_land(from: Vector3, dist: float) -> Vector3:
	var shape := world().shape
	for i in 24:
		var a := TAU * i / 24.0
		var p := from + Vector3(cos(a), 0.0, sin(a)) * dist
		var ok := true
		for off: Vector3 in [Vector3.ZERO, Vector3(0, 0, 25), Vector3(8, 0, 0), Vector3(0, 0, 8), Vector3(-8, 0, 0)]:
			var h := shape.height_at(p.x + off.x, p.z + off.z)
			if h < TerrainShape.SEA_LEVEL + 2.0 or absf(h - shape.height_at(p.x, p.z)) > 4.0:
				ok = false
		if ok:
			return _ground(p)
	return _ground(from + Vector3(dist, 0.0, 0.0))


func _ground(at: Vector3) -> Vector3:
	return Vector3(at.x, world().shape.height_at(at.x, at.z), at.z)


func _until(done: Callable, seconds: float) -> bool:
	var deadline := game_msec() + int(seconds * 1000.0)
	while game_msec() < deadline:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()


## A picture of the mate and the nest from the side, a little above.
func _shot(label: String, at: Dragon) -> void:
	var d := dragon()
	var a := at.global_position
	var b := d.global_position
	var mid := (a + b) * 0.5
	var along := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var across := Vector3(-along.z, 0.0, along.x).normalized() if along.length() > 0.1 else Vector3.RIGHT
	var cam := camera()
	cam.global_position = mid + across * 16.0 + Vector3.UP * 6.0
	cam.look_at(mid + Vector3.UP * 2.0)
	await wait_seconds(0.4)
	dragon()

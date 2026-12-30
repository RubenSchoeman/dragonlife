extends AbilityScenario
## Phase 9 task 2: wild dragons. The nearest territory (worked out from the
## seed) gets its dragon when the player comes near; it rests at its lair,
## flies a round of its territory and lands again; it goes when the player
## is far away and is there again on return; killed, it stays dead for two
## in-game days; the `wild` command lists, makes and switches them off. On
## the test level: its one placed territory (TestLevelShape.TERRITORIES, an
## earth adult 1.5 km west); the seed's rolls are in the unit tests
## (test_territories).
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []


func timeout_seconds() -> float:
	return 120.0


func wants_wild() -> bool:
	return true


func run() -> void:
	var d := dragon()
	var s := session()
	var service := s.wild
	# Not about how it takes other dragons (scenario wild_aggression is).
	service.aggressive = false
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	DebugConsole.execute("creative on")
	var map := service.map()
	var t := map.nearest(d.global_position)
	check(t != null, "A territory lies within 4 km of the start")
	if t == null:
		return
	note("territory", t.describe())
	note("territory_from_start", Territories.flat(t.lair, d.global_position))
	note("wild_at_start", service.wild.size())
	var again := Territories.new(world().shape, world().biomes, map.species, map.nests, GrowthRules.stages()).territory_of(t.cell)
	check(again != null and again.lair == t.lair and again.species == t.species and again.stage == t.stage, "Worked out again it is the same territory")
	for nest in map.nests:
		check(nest.distance_to(Vector2(t.lair.x, t.lair.z)) >= Territories.NEST_CLEARANCE, "The lair is clear of the nests")

	# Coming near brings its dragon in, at the lair.
	var away := Vector3(d.global_position.x - t.lair.x, 0.0, d.global_position.z - t.lair.z).normalized()
	if away == Vector3.ZERO:
		away = Vector3.RIGHT
	if service.in_cell(t.cell) == null:
		_go(t.lair + away * (Territories.SPAWN_RADIUS + 60.0))
		await wait_seconds(1.2)
		check(service.in_cell(t.cell) == null, "From further than %.0f m its dragon is not there" % Territories.SPAWN_RADIUS)
	_go(t.lair + away * (Territories.SPAWN_RADIUS - 100.0))
	check(await _until(func() -> bool: return service.in_cell(t.cell) != null, 4.0), "Within %.0f m of the lair its dragon is there" % Territories.SPAWN_RADIUS)
	var w := service.in_cell(t.cell)
	if w == null:
		return
	# Fed and watered: this scenario is about resting and patrolling.
	w.brain.hunger = 0.0
	w.brain.thirst = 0.0
	var wd := w.dragon
	var wild_id := wd.net_id
	await wait_physics_frames(3)
	check(wd.owner_peer == 0 and wd.player_name == WildDragonService.NAME, "It is nobody's dragon (owner %d, %s)" % [wd.owner_peer, wd.player_name])
	check(wd.species == t.species and wd.stage == t.stage, "the territory's %s %s (%s %s)" % [t.species.id, t.stage.id, wd.species.id, wd.stage.id])
	check(s.dragons.get(wild_id) == wd and s.npc_of(wd) != null and s.npc_of(wd).kind == NpcDragon.KIND_WILD, "known to the session as a wild NPC dragon")
	check(Territories.flat(wd.global_position, t.lair) < 1.0, "at its lair (%.1f m off)" % Territories.flat(wd.global_position, t.lair))
	var ground := world().shape.height_at(wd.global_position.x, wd.global_position.z)
	check(absf(wd.global_position.y - ground) < 0.3 and wd.motion.mode == DragonMode.GROUND, "standing on the ground (%.2f m off)" % (wd.global_position.y - ground))
	check(wd.vitals.health.is_full(), "at full health (%.0f)" % wd.vitals.health.value)
	check(service.live_cells.size() <= WildDragonService.MAX_LIVE, "No more than %d at once (%d)" % [WildDragonService.MAX_LIVE, service.live_cells.size()])
	for other: WildDragon in service.wild.values():
		check(Territories.flat(other.territory.lair, d.global_position) <= Territories.DESPAWN_RADIUS, "Only those near the player are there (%s)" % other.territory.describe())
	note("wild_near", service.wild.size())

	# Resting.
	w.brain.state = WildBrain.State.REST
	w.brain.hours_to_patrol = 5.0
	_go(t.lair + away * 22.0)
	check(await wait_for_landing(60.0), "The player lands beside the lair")
	await wait_seconds(2.0)
	check(w.brain.state == WildBrain.State.REST and Territories.flat(wd.global_position, t.lair) < 1.5, "It rests at its lair (%s)" % w.brain.state_name())
	check(not wd.vitals.dead and wd.vitals.health.is_full(), "and takes no notice of the player yet")
	var said := DebugConsole.execute("wild")
	note("wild_command", said)
	check(said.contains("wild %s %s resting" % [t.species.id, t.stage.id]) and said.contains("Nearest territory"), "wild lists it")
	await _shot("resting", wd)

	# A round of the territory.
	said = DebugConsole.execute("wild patrol")
	check(said.contains("start a round"), "wild patrol sends it off (%s)" % said)
	check(await _until(func() -> bool: return w.brain.state == WildBrain.State.PATROL and wd.motion.mode == DragonMode.AIR, 3.0), "It takes off (%s)" % w.brain.state_name())
	check(wd.motion.flapping, "flapping")
	if not is_headless():
		await wait_seconds(2.5)
		await _shot("patrol", wd)
	var t0 := game_msec()
	var furthest := [0.0]
	var highest := [0.0]
	var lowest := [INF]
	var round_done := await _until(func() -> bool:
		var p := wd.global_position
		furthest[0] = maxf(furthest[0], Territories.flat(p, t.lair))
		highest[0] = maxf(highest[0], p.y - t.lair.y)
		lowest[0] = minf(lowest[0], p.y - world().shape.height_at(p.x, p.z))
		return w.brain.patrols >= 1, 240.0)
	note("round_seconds", (game_msec() - t0) / 1000.0)
	note("round_furthest", furthest[0])
	note("round_highest", highest[0])
	note("round_lowest_over_ground", lowest[0])
	check(round_done, "It flies its round and comes home (%s)" % w.brain.state_name())
	check(furthest[0] > WildBrain.PATROL_RADIUS * 0.8 and furthest[0] < WildBrain.PATROL_RADIUS * 1.3, "about %.0f m out (%.0f)" % [WildBrain.PATROL_RADIUS, furthest[0]])
	check(highest[0] > WildBrain.PATROL_HEIGHT * 0.6, "high over its lair (%.0f m)" % highest[0])
	check(lowest[0] > -0.5, "never under the ground (%.1f m)" % lowest[0])
	await wait_physics_frames(3)
	check(wd.motion.mode != DragonMode.AIR and Territories.flat(wd.global_position, t.lair) < WildBrain.LAIR_ARRIVE + 0.5, "landed at its lair (%.1f m off)" % Territories.flat(wd.global_position, t.lair))
	check(w.brain.state == WildBrain.State.REST and w.brain.hours_to_patrol >= WildBrain.REST_HOURS_MIN - 0.1, "and rests for hours (%.1f)" % w.brain.hours_to_patrol)

	# Far away it goes; back again it is there.
	_go(t.lair + away * (Territories.DESPAWN_RADIUS + 150.0))
	check(await _until(func() -> bool: return not s.dragons.has(wild_id), 4.0), "With the player %.0f m away it is taken out" % (Territories.DESPAWN_RADIUS + 150.0))
	check(service.in_cell(t.cell) == null and not s.npcs.has(wild_id), "and forgotten")
	_go(t.lair + away * 22.0)
	check(await _until(func() -> bool: return service.in_cell(t.cell) != null, 4.0), "Back near the lair it is there again")
	w = service.in_cell(t.cell)
	if w == null:
		return
	check(w.dragon.net_id != wild_id and w.dragon.species == t.species and w.dragon.stage == t.stage, "the same kind of dragon (a new node)")
	w.brain.hunger = 0.0
	w.brain.thirst = 0.0

	# Killed, it leaves its body and its territory stays empty for two days.
	wild_id = w.dragon.net_id
	w.npc.hurt(100000.0, d.net_id)
	check(await _until(func() -> bool: return not s.dragons.has(wild_id), 2.0), "Killed, it is removed")
	check(service.deaths == 1 and service.in_cell(t.cell) == null and service.is_dead(t.cell), "and its territory is empty")
	var body := _body(t.species.id)
	check(body != null and Territories.flat(body.position, t.lair) < 3.0, "Its body lies at the lair")
	await wait_seconds(1.5)
	check(service.in_cell(t.cell) == null, "No new one comes at once")
	check(DebugConsole.execute("wild").contains("its dragon was killed"), "wild says so")
	var clock := world().clock
	clock.seconds += WildDragonService.DEAD_DAYS * clock.day_length - 5.0
	await wait_seconds(1.5)
	check(service.in_cell(t.cell) == null, "nor before two in-game days are over")
	clock.seconds += 6.0
	check(await _until(func() -> bool: return service.in_cell(t.cell) != null, 4.0), "After two days another lives there")

	# The console makes one whose lair is where the player stands.
	check(await wait_for_landing(60.0), "The player stands on the ground")
	var before := service.wild.size()
	said = DebugConsole.execute("wild ice juvenile")
	note("wild_make", said)
	check(service.wild.size() == before + 1, "wild ice juvenile makes one (%s)" % said)
	var made: WildDragon = null
	for other: WildDragon in service.wild.values():
		if not other.territory.from_seed:
			made = other
	check(made != null and made.dragon.species.id == &"ice" and made.dragon.stage.id == &"juvenile", "an ice juvenile")
	if made != null:
		check(Territories.flat(made.territory.lair, d.global_position) < 1.0, "with its lair where the player stands")
		check(service.live_cells.size() == before, "not counted as a territory's dragon")
	check(DebugConsole.execute("wild fire egg").begins_with("Unknown stage"), "No wild eggs")

	# Off.
	said = DebugConsole.execute("wild off")
	check(service.wild.is_empty() and service.live_cells.is_empty(), "wild off removes them all (%s)" % said)
	var left := 0
	for npc: NpcDragon in s.npcs.values():
		if npc.kind == NpcDragon.KIND_WILD:
			left += 1
	check(left == 0 and s.dragons.size() == 1, "Only the player's dragon is left (%d dragons)" % s.dragons.size())
	await wait_seconds(1.2)
	check(service.wild.is_empty(), "None comes while they are off")
	check(DebugConsole.execute("wild").begins_with("No wild dragons (switched off)"), "wild says they are off")
	DebugConsole.execute("wild on")
	check(await _until(func() -> bool: return service.in_cell(t.cell) != null, 4.0), "wild on brings them back")
	service.enabled = false


## Puts the player's dragon just over the ground (or the water) at `at`.
func _go(at: Vector3) -> void:
	var h := maxf(world().shape.height_at(at.x, at.z), TerrainShape.SEA_LEVEL)
	session().teleport_local(Vector3(at.x, h + 1.5, at.z))


func _body(species_id: StringName) -> FoodItem:
	for item: FoodItem in world().items.items.values():
		if item.dragon_type == species_id and item.carried_by == 0:
			return item
	return null


## Waits until `done` returns true; false after `seconds` of game time.
func _until(done: Callable, seconds: float) -> bool:
	var deadline := game_msec() + int(seconds * 1000.0)
	while game_msec() < deadline:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()


## The camera looks past the player's dragon at `at`.
func _shot(label: String, at: Dragon) -> void:
	if is_headless():
		return
	var d := dragon()
	var to := at.global_position - d.global_position
	# A little aside, so the player's own dragon is not in the way.
	main().dragon_camera.yaw = atan2(-to.x, -to.z) + 0.35
	main().dragon_camera.pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()) - 0.1, -0.3, 0.2)
	await wait_seconds(0.8)

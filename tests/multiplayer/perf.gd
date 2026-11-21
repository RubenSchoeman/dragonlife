extends Scenario
## Phase 13 task 5: the dedicated server's tick with players spread out,
## run by tools/run_perf_server.sh: one headless dedicated server and
## PERF_BOTS headless bot clients (one of each species, so each has its
## mother). The server spreads the bots 1.5 km apart round the world, lets
## animals and wild dragons come round each, then measures its own tick
## (PerfStats) for MEASURE_SECONDS while the bots fly circles. The first
## bot circles FARM_OFFSET m from a farm (Phase 26: its pens, farmers and
## fields live). Notes go to out/perf_server/perf.json.

const START_STAGE := &"juvenile"
const RING := 1500.0
const SETTLE_SECONDS := 15.0
const MEASURE_SECONDS := 45.0
## The server's tick per second of play (1000 = a whole core). The
## budget leaves the server room for 16 players.
const BUDGET_SERVER_MS_PER_S := 150.0
## The first bot starts this far (m) from the farm nearest its spot (its
## circles keep it in the farm's range and out of its farmers' sight).
const FARM_OFFSET := 300.0

var _done := false


func timeout_seconds() -> float:
	return 240.0


func wants_fauna() -> bool:
	return true


func wants_mother() -> bool:
	return true


func wants_wild() -> bool:
	return true


func wants_farms() -> bool:
	return true


func run() -> void:
	if main().config.mode == NetConfig.Mode.DEDICATED:
		await _run_server()
	else:
		await _run_bot()


func _run_server() -> void:
	var session := main().session
	var bots := int(OS.get_environment("PERF_BOTS")) if OS.get_environment("PERF_BOTS").is_valid_int() else 4
	var joined := await _wait_until(func() -> bool: return session.players.size() >= bots, 90.0)
	check(joined, "%d bots should join (got %d)" % [bots, session.players.size()])
	if not joined:
		return
	DebugConsole.execute("creative on")
	var centre := world().shape.find_land(Vector2.ZERO)
	var i := 0
	for peer: int in session.players:
		var angle := TAU * i / bots
		var spot := world().shape.find_land(centre + Vector2(cos(angle), sin(angle)) * RING)
		if i == 0:
			var farm := world().farm_sites().nearest(Vector3(spot.x, 0.0, spot.y), 1200.0)
			if farm != null:
				var out := Vector2(spot.x - farm.centre.x, spot.y - farm.centre.z).normalized()
				spot = Vector2(farm.centre.x, farm.centre.z) + out * FARM_OFFSET
				note("farm", String(farm.id))
		var h := maxf(world().shape.height_at(spot.x, spot.y), TerrainShape.SEA_LEVEL)
		session.teleport_player(peer, Vector3(spot.x, h + 30.0, spot.y))
		i += 1
	await wait_seconds(SETTLE_SECONDS)
	PerfStats.reset()
	var ticks0 := session.tick
	await wait_seconds(MEASURE_SECONDS)
	var span := PerfStats.seconds()
	var parts := PerfStats.report(span)
	note("players", session.players.size())
	note("animals", session.fauna.sim.creatures.size())
	note("npc_dragons", session.npcs.size())
	note("wild", session.wild.wild.size())
	note("mothers", session.mothers.mothers.size())
	note("ticks_per_s", snappedf((session.tick - ticks0) / span, 0.1))
	note("farm_animals", session.fauna.farm_animals.live_count())
	note("farmers", session.fauna.farm_work.live_count())
	note("parts", parts)
	var spread := INF
	var players: Array = session.players.values()
	for a in players.size():
		for b in range(a + 1, players.size()):
			spread = minf(spread, Territories.flat((players[a] as NetPlayer).dragon.global_position, (players[b] as NetPlayer).dragon.global_position))
	note("nearest_players_m", snappedf(spread, 1.0))
	var server := float(parts.get("session", {}).get("ms_per_s", 0.0))
	note("server_ms_per_s", server)
	note("server_avg_tick_us", parts.get("session", {}).get("avg_us", 0.0))
	note("server_worst_tick_us", parts.get("session", {}).get("max_us", 0))
	print("[perf] server, %d players:\n%s" % [players.size(), PerfStats.describe(span)])
	check(spread > RING * 0.5, "The players should be far apart (nearest %.0f m)" % spread)
	check(session.fauna.sim.creatures.size() > bots * 10, "Animals should live round every player (%d)" % session.fauna.sim.creatures.size())
	check(server < BUDGET_SERVER_MS_PER_S, "The server's tick should take under %.0f ms per second (got %.1f)" % [BUDGET_SERVER_MS_PER_S, server])
	check((session.tick - ticks0) / span > 55.0, "The server should keep its 60 ticks per second")
	check(session.fauna.farm_work.live_count() > 0 and session.fauna.farm_animals.live_count() > 0, "A farm's farmers and animals are out near the first bot")
	finish.rpc()
	await wait_seconds(0.5)


func _run_bot() -> void:
	check(await _wait_until(func() -> bool: return main().dragon != null, 60.0), "The bot should be welcomed and get a dragon")
	if failures.size() > 0:
		return
	var d := dragon()
	var t := 0.0
	while not _done and t < timeout_seconds() - 10.0:
		await get_tree().physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		# Wide circles about 40 m over the ground.
		var ground := maxf(world().shape.height_at(d.global_position.x, d.global_position.z), TerrainShape.SEA_LEVEL)
		d.input.flap = d.global_position.y - ground < 40.0
		d.input.move = Vector2(0.0, 1.0)
		d.input.look_yaw = wrapf(t * 0.1, -PI, PI)
	d.input.clear()
	check(_done, "The server should say when it is done")


@rpc("authority", "call_remote", "reliable")
func finish() -> void:
	_done = true


func _wait_until(done: Callable, seconds: float) -> bool:
	var t := 0.0
	while not done.call():
		if t > seconds:
			return false
		await wait_seconds(0.25)
		t += 0.25
	return true

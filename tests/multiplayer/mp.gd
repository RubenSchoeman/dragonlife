extends Scenario
## Phase 3 multiplayer test, run by tools/run_mp_test.sh: one headless
## dedicated server and two headless bot clients (BotA, then BotB a few
## seconds later) all run this script. The server side directs the bots by
## RPC (this node is /root/ScenarioRunner/Scenario on every machine) and
## checks join, late join, seeing each other in the right place, flying,
## server teleport, refused cheating moves, range and leaving.

const NEAR := 1.0

## Server: reply id -> result. Bot: queued commands.
var _replies := {}
var _commands: Array[Dictionary] = []
var _next_command := 1
## Server: bot name -> peer id, filled by `bot_ready`.
var _bots := {}


func timeout_seconds() -> float:
	return 240.0


func run() -> void:
	if main().config.mode == NetConfig.Mode.DEDICATED:
		await _run_server()
	else:
		await _run_bot()


# --- Server (director) --------------------------------------------------------

func _run_server() -> void:
	var session := main().session
	check(main().dragon == null, "A dedicated server should have no dragon of its own")
	check(await _wait_until(func() -> bool: return _bots.has("BotA"), 60.0), "BotA should join and land")
	check(await _wait_until(func() -> bool: return _bots.has("BotB"), 60.0), "BotB should join later and land")
	if failures.size() > 0:
		return
	var a: int = _bots["BotA"]
	var b: int = _bots["BotB"]
	var pa: NetPlayer = session.players[a]
	var pb: NetPlayer = session.players[b]
	var id_a := pa.dragon.net_id
	var id_b := pb.dragon.net_id
	check(pa.dragon.global_position.distance_to(pb.dragon.global_position) > 5.0, "Players should spawn apart")

	# Late join: BotB was told about BotA, and BotA about BotB.
	await wait_seconds(1.0)
	var view_a := await ask(a, "view")
	var view_b := await ask(b, "view")
	check(_near(view_b, id_a, pa.dragon.global_position, NEAR), "BotB (late joiner) should see BotA where the server has it: %s" % _miss(view_b, id_a, pa.dragon.global_position))
	check(_near(view_a, id_b, pb.dragon.global_position, NEAR), "BotA should see BotB where the server has it: %s" % _miss(view_a, id_b, pb.dragon.global_position))
	check(_near(view_a, id_a, pa.dragon.global_position, NEAR), "The server's copy of BotA should match BotA's own dragon")

	# BotA flies; BotB watches it go.
	var start := pa.dragon.global_position
	var flight := ask_later(a, "fly", {"seconds": 4.0})
	await wait_seconds(2.5)
	var server_mid := pa.dragon.global_position
	view_b = await ask(b, "view")
	note("mid_flight_error_m", _distance(view_b, id_a, server_mid))
	check(_near(view_b, id_a, server_mid, 12.0), "Mid-flight, BotB should see BotA close to where the server has it: %s" % _miss(view_b, id_a, server_mid))
	check(pa.dragon.motion.mode == DragonMode.AIR, "The server should see BotA flying")
	var flown := await _reply(flight, 60.0)
	check(flown.get("landed", false), "BotA should land after its flight")
	await wait_seconds(1.0)
	var landed := pa.dragon.global_position
	note("flight_m", start.distance_to(landed))
	check(start.distance_to(landed) > 40.0, "BotA should have flown more than 40 m (got %.0f)" % start.distance_to(landed))
	view_a = await ask(a, "view")
	view_b = await ask(b, "view")
	check(_near(view_a, id_a, landed, NEAR), "After landing the server should have BotA where BotA is: %s" % _miss(view_a, id_a, landed))
	check(_near(view_b, id_a, landed, NEAR), "After landing BotB should see BotA there too: %s" % _miss(view_b, id_a, landed))
	check(pa.rejected_moves == 0 and pb.rejected_moves == 0, "Honest moves should never be rejected (%d, %d)" % [pa.rejected_moves, pb.rejected_moves])
	note("reports_a", pa.reports)

	# The server moves BotA (teleport command): BotA's own dragon follows.
	var target := _ground_point(landed + Vector3(150.0, 0.0, 0.0))
	session.teleport_player(a, target)
	await wait_seconds(2.0)
	view_a = await ask(a, "view")
	check(_near(view_a, id_a, target, 3.0), "BotA should be moved by the server's teleport: %s" % _miss(view_a, id_a, target))
	check(pa.rejected_moves == 0, "A server teleport is not a rejected move")
	await ask(a, "settle")

	# Cheats: BotA moves itself 400 m in one tick, then into the ground.
	var before := pa.dragon.global_position
	await ask(a, "cheat", {"offset": Vector3(400.0, 0.0, 0.0)})
	await wait_seconds(1.5)
	view_a = await ask(a, "view")
	check(pa.rejected_moves == 1, "A 400 m jump should be rejected (rejected %d)" % pa.rejected_moves)
	check(_near(view_a, id_a, before, 3.0), "BotA should be put back after the jump: %s" % _miss(view_a, id_a, before))
	await ask(a, "settle")
	before = pa.dragon.global_position
	await ask(a, "cheat", {"offset": Vector3(0.0, -4.0, 0.0)})
	await wait_seconds(1.5)
	view_a = await ask(a, "view")
	check(pa.rejected_moves == 2, "Moving into the ground should be rejected (rejected %d)" % pa.rejected_moves)
	check(_near(view_a, id_a, before, 3.0), "BotA should be put back out of the ground: %s" % _miss(view_a, id_a, before))
	await ask(a, "settle")

	# Range: far away, the two bots forget each other; back, they meet again.
	var home := pa.dragon.global_position
	session.teleport_player(a, _ground_point(home + Vector3(3000.0, 0.0, 0.0)))
	await wait_seconds(2.0)
	view_a = await ask(a, "view")
	view_b = await ask(b, "view")
	check(not view_b.has(id_a), "BotB should forget BotA 3 km away")
	check(not view_a.has(id_b), "BotA should forget BotB 3 km away")
	check(pa.dragon.global_position.distance_to(home) > 2500.0, "The server should have BotA far away")
	session.teleport_player(a, home)
	await ask(a, "settle")
	await wait_seconds(1.0)
	view_b = await ask(b, "view")
	check(_near(view_b, id_a, pa.dragon.global_position, NEAR), "BotB should see BotA again when it comes back: %s" % _miss(view_b, id_a, pa.dragon.global_position))
	check(pa.rejected_moves == 2, "Coming back by server teleport should not be rejected")

	# Leave.
	ask_later(a, "leave")
	check(await _wait_until(func() -> bool: return not session.players.has(a), 10.0), "The server should drop BotA when it leaves")
	await wait_seconds(1.0)
	view_b = await ask(b, "view")
	check(not view_b.has(id_a), "BotB should see BotA's dragon go")
	check(not session.dragons.has(id_a), "BotA's dragon should be gone on the server")
	var clock_error := absf(float(view_b["time"]) - world().clock.seconds)
	note("clock_error_s", clock_error)
	check(clock_error < 0.5, "BotB's world clock should match the server's (off by %.2f s)" % clock_error)
	note("net", session.describe())
	await ask(b, "finish")


## Sends a command to a bot and waits for its reply.
func ask(peer: int, command: String, args: Dictionary = {}) -> Dictionary:
	return await _reply(ask_later(peer, command, args), 30.0)


## Sends a command; returns its id for `_reply`.
func ask_later(peer: int, command: String, args: Dictionary = {}) -> int:
	var id := _next_command
	_next_command += 1
	bot_command.rpc_id(peer, id, command, args)
	return id


func _reply(id: int, timeout: float) -> Dictionary:
	if not await _wait_until(func() -> bool: return _replies.has(id), timeout):
		check(false, "Bot command %d got no reply" % id)
		return {}
	return _replies[id]


func _wait_until(condition: Callable, timeout: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await get_tree().physics_frame
	return false


func _ground_point(p: Vector3) -> Vector3:
	return Vector3(p.x, maxf(world().shape.height_at(p.x, p.z), TerrainShape.SEA_LEVEL) + 1.0, p.z)


func _distance(view: Dictionary, id: int, where: Vector3) -> float:
	return (view[id] as Vector3).distance_to(where) if view.has(id) else INF


func _near(view: Dictionary, id: int, where: Vector3, tolerance: float) -> bool:
	return _distance(view, id, where) <= tolerance


func _miss(view: Dictionary, id: int, where: Vector3) -> String:
	if not view.has(id):
		return "not seen at all"
	return "off by %.2f m" % _distance(view, id, where)


@rpc("any_peer", "call_remote", "reliable")
func bot_ready(bot_name: String) -> void:
	_bots[bot_name] = multiplayer.get_remote_sender_id()


@rpc("any_peer", "call_remote", "reliable")
func bot_reply(id: int, result: Dictionary) -> void:
	_replies[id] = result


# --- Bot --------------------------------------------------------------------------

func _run_bot() -> void:
	check(await _wait_until(func() -> bool: return main().dragon != null, 30.0), "The bot should be welcomed and get a dragon")
	if failures.size() > 0:
		return
	var d := dragon()
	check(await wait_for_landing(60.0), "The bot's dragon should land after spawning")
	bot_ready.rpc_id(1, main().config.player_name)
	while true:
		if _commands.is_empty():
			if not await _wait_until(func() -> bool: return not _commands.is_empty(), 200.0):
				check(false, "The server stopped sending commands")
				return
		var c: Dictionary = _commands.pop_front()
		var result := {}
		match c["command"]:
			"view":
				result["time"] = world().clock.seconds
				for id: int in main().session.dragons:
					result[id] = (main().session.dragons[id] as Dragon).global_position
			"fly":
				d.input.look_yaw = d.motion.yaw
				d.input.move = Vector2(0.0, 1.0)
				d.input.flap = true
				await wait_seconds(c["args"]["seconds"])
				d.input.flap = false
				d.input.move = Vector2(0.0, -1.0)  # brake down to land
				result["landed"] = await wait_for_landing(30.0)
				d.input.clear()
			"settle":
				result["landed"] = await wait_for_landing(30.0)
				await wait_physics_frames(30)
			"cheat":
				# Moves without asking the server, as a cheating client would.
				d.teleport(d.global_position + (c["args"]["offset"] as Vector3))
			"leave":
				bot_reply.rpc_id(1, c["id"], result)
				await wait_seconds(0.2)
				multiplayer.multiplayer_peer.close()
				note("left", true)
				check(true, "Left the game")
				return
			"finish":
				bot_reply.rpc_id(1, c["id"], result)
				await wait_seconds(0.2)
				check(true, "Finished")
				return
		bot_reply.rpc_id(1, c["id"], result)


@rpc("authority", "call_remote", "reliable")
func bot_command(id: int, command: String, args: Dictionary) -> void:
	_commands.append({"id": id, "command": command, "args": args})

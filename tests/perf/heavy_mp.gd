extends "res://tests/perf/heavy.gd"
## Multiplayer at the highest video options (tools/perf_heavy_mp.sh): this
## machine's window is the host or a client of a dedicated server, with
## PERF_BOTS headless players about. docs/PERFORMANCE.md.
##   --measure       this process has the window and measures
##   --spread=<m>    the bots fly circles this far from the route's start
##                   (60: all in view, 1500: each loads its own land)

var _done := false


func run() -> void:
	_args = Cmdline.user_args()
	_off = str(_args.get("off", "")).split(",", false)
	var s := main().session
	var bots := int(OS.get_environment("PERF_BOTS"))
	if s.is_server():
		DebugConsole.execute("creative on")
	if _args.has("measure"):
		while main().dragon == null or main().world == null:  # a client waits to be let in
			await wait_seconds(0.25)
		add_child(probe)
		probe.terrain = world().terrain
		_use_options()
		main().session.teleport_local(Vector3(ROUTE.x, _ground(ROUTE.x, ROUTE.y) + 3.0, ROUTE.y))
		var t0 := Time.get_ticks_msec()
		while _others() < bots and Time.get_ticks_msec() - t0 < 90000:
			await wait_seconds(0.5)
		note("others", _others())
		check(_others() >= bots or str(_args.get("spread", "60")).to_float() > 800.0, "%d bots in the game (%d seen)" % [bots, _others()])
		await wait_seconds(10.0)  # they reach their circles
		main().dragon_camera.yaw = 0.0
		await _measure("mp_ground", 20.0, func(_dt: float) -> void: pass)
		_to_route()
		await _measure("mp_flight", 25.0, _fly.bind(40.0))
		note("others_at_end", _others())
		finish.rpc()
		await wait_seconds(1.0)
	elif main().config.mode == NetConfig.Mode.DEDICATED:
		await _until_done()
		note("parts", PerfStats.report())
		note("players", s.players.size())
		check(true, "served")
	else:
		await _bot()


## Other players this machine knows about.
func _others() -> int:
	var s := main().session
	if s.is_server():
		return s.players.size() - 1
	return s.bodies.values().filter(func(b: PlayerBody) -> bool: return b.player_name.begins_with("Bot")).size()


func _bot() -> void:
	var t0 := Time.get_ticks_msec()
	while main().dragon == null and Time.get_ticks_msec() - t0 < 60000:
		await wait_seconds(0.25)
	check(main().dragon != null, "The bot has a dragon")
	if main().dragon == null:
		return
	var d := dragon()
	var spread := str(_args.get("spread", "60")).to_float()
	var number := int(str(_args.get("name", "Bot1")).trim_prefix("Bot"))
	var a := TAU * number / maxf(float(OS.get_environment("PERF_BOTS")), 1.0)
	var c := ROUTE + Vector2(cos(a), sin(a)) * spread if spread > 200.0 else ROUTE
	var r := 60.0 if spread > 200.0 else spread * (0.5 + 0.2 * number)
	main().session.teleport_local(Vector3(c.x + r, _ground(c.x + r, c.y) + 40.0, c.y))
	while not _done and Time.get_ticks_msec() - t0 < 500000:
		await get_tree().physics_frame
		var flat := Vector2(d.global_position.x - c.x, d.global_position.z - c.y)
		var want := flat.orthogonal().normalized() - flat.normalized() * clampf((flat.length() - r) / 30.0, -0.8, 1.5)
		d.input.look_yaw = atan2(-want.x, -want.y)
		d.input.move = Vector2(0.0, 1.0)
		d.input.flap = d.global_position.y < _ground(d.global_position.x, d.global_position.z) + 25.0 + 6.0 * number
	d.input.clear()
	check(_done, "Told that the measuring is done")


func _until_done() -> void:
	var t0 := Time.get_ticks_msec()
	while not _done and Time.get_ticks_msec() - t0 < 500000:
		await wait_seconds(0.25)
	await wait_seconds(0.5)


@rpc("any_peer", "call_remote", "reliable")
func finish() -> void:
	_done = true

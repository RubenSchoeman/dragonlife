extends Scenario
## Phase 13 task 7: the bot of the release smoke test (tools/export.sh). A
## bot joins a dedicated server started by the build's own server.sh, is
## welcomed, gets a dragon that lands on the terrain it made itself, walks,
## and is seen by the server (`players` over the server's stdin is checked
## by the script). The bot side only; the server runs no scenario.


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	check(main().config.mode == NetConfig.Mode.CLIENT, "The bot is a client")
	var t := Time.get_ticks_msec()
	while main().dragon == null and Time.get_ticks_msec() - t < 30000:
		await wait_frames(5)
	check(main().dragon != null, "The server welcomes the bot and gives it a dragon")
	if main().dragon == null:
		return
	note("welcome_ms", Time.get_ticks_msec() - t)
	var d := dragon()
	check(await wait_for_landing(60.0), "The bot's dragon lands on the terrain")
	var start := d.global_position
	d.input.look_yaw = d.motion.yaw
	d.input.move = Vector2(0.0, 1.0)
	await wait_seconds(2.0)
	d.input.move = Vector2.ZERO
	await wait_seconds(1.0)
	var walked := Vector2(d.global_position.x - start.x, d.global_position.z - start.z).length()
	note("walked_m", walked)
	check(walked > 3.0, "It walks, and the server accepts the moves (%.1f m)" % walked)
	check(main().session.dragons.size() >= 1, "It sees its dragon in the session")

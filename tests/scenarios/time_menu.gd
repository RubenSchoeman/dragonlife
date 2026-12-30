extends Scenario
## The time menu (singleplayer): play, pause, x2, x4, x8 at the top right.
## Fast forward runs in-game time faster (the clock, growth); pause stops
## the game and the clock; play goes back to normal. Keys and the console
## command do the same. Screenshots: menu, paused.
const TAGS := ["smoke", "visual"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func run() -> void:
	var d := dragon()
	check(await wait_for_landing(60.0), "The dragon lands")
	var m := main()
	var session := m.session
	var clock := m.world.clock
	check(m.time_menu != null and m.time_menu.is_inside_tree(), "There is a time menu")
	check(session.can_control_time(), "Singleplayer may control time")
	var row: Control = m.time_menu.get_node("Box/Buttons")
	check(row.visible and row.get_child_count() == 5, "Five buttons: play, pause, x2, x4, x8")
	var rect := row.get_global_rect()
	var view := m.get_viewport().get_visible_rect().size
	note("menu_rect", [rect.position.x, rect.position.y, rect.size.x, rect.size.y, view.x])
	if not is_headless():
		check(rect.end.x > view.x - 40.0 and rect.position.y < 40.0, "The menu is at the top right")

	# x8 by its button: the clock and growth run eight times as fast.
	(row.get_child(4) as Button).pressed.emit()
	check(clock.speed == 8.0 and clock.rate() == 8.0, "x8 sets the clock's speed (%.1f)" % clock.speed)
	var age := d.age_days
	var t := clock.seconds
	await wait_seconds(1.0)
	var clock_gain := (clock.seconds - t)
	var age_gain := d.age_days - age
	note("x8", {"clock_seconds_per_second": clock_gain, "age_days": age_gain})
	check(clock_gain > 5.0, "In-game time runs about 8 times as fast (%.1f s in 1 s)" % clock_gain)
	check(age_gain > 0.0, "The dragon grows")
	await screenshot("menu")

	# Pause by its button: the clock, growth and the game stop.
	(row.get_child(1) as Button).pressed.emit()
	check(m.get_tree().paused and session.time_control.paused, "Pause pauses the game")
	t = clock.seconds
	age = d.age_days
	var pos := d.global_position
	await wait_frames(30)
	check(clock.seconds == t and d.age_days == age, "Paused, the clock and growth stand still")
	check(d.global_position.distance_to(pos) < 0.001, "Paused, the dragon does not move")
	check(m.console.process_mode == Node.PROCESS_MODE_ALWAYS, "The console works while paused")
	check(DebugConsole.execute("speed").contains("Paused"), "speed shows the state")
	await screenshot("paused")

	# The pause key unpauses at the speed it had.
	_key("time_pause")
	await wait_frames(3)
	check(not m.get_tree().paused and clock.speed == 8.0, "The pause key plays again at x8")
	_key("time_slower")
	await wait_frames(3)
	check(clock.speed == 4.0, "The slower key goes to x4 (%.1f)" % clock.speed)

	# Play: normal speed. The console does the same.
	(row.get_child(0) as Button).pressed.emit()
	check(clock.speed == 1.0 and not m.get_tree().paused, "Play is normal speed")
	check(DebugConsole.execute("speed 2") == "Time: x2" and clock.speed == 2.0, "speed 2")
	check(DebugConsole.execute("speed pause") == "Time: Paused" and m.get_tree().paused, "speed pause")
	check(DebugConsole.execute("speed play") == "Time: x1" and not m.get_tree().paused, "speed play")
	check(DebugConsole.execute("speed up").begins_with("usage"), "a wrong word gives the usage")
	# The world's own time scale (saved) still works and multiplies.
	DebugConsole.execute("timescale 3")
	DebugConsole.execute("speed 2")
	check(clock.rate() == 6.0, "time scale × speed (%.1f)" % clock.rate())
	DebugConsole.execute("timescale 1")
	DebugConsole.execute("speed play")


func _key(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)

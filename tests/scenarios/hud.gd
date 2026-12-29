extends Scenario
## Phase 5: the HUD shows the player's vitals, and the on-screen console
## runs commands while the dragon ignores the keyboard.
const TAGS := ["smoke", "visual"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func run() -> void:
	var d := dragon()
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	var m := main()
	check(m.hud != null and m.hud.is_inside_tree(), "There should be a HUD")
	check(m.console != null and not m.console.is_open(), "The console should start closed")

	# Different bar lengths for the picture.
	DebugConsole.execute("setvital food 60")
	DebugConsole.execute("setvital water 35")
	DebugConsole.execute("setvital stamina 80")
	DebugConsole.execute("setvital health 90")
	await wait_frames(5)
	await screenshot("bars")

	# Open the console as the key would, run a command through its line.
	var event := InputEventAction.new()
	event.action = "toggle_console"
	event.pressed = true
	Input.parse_input_event(event)
	await wait_frames(3)
	check(m.console.is_open(), "The toggle_console action should open the console")
	check(not m.controller.enabled, "The dragon should ignore the keyboard while the console is open")
	m.console._on_submitted("vitals")
	check(m.console._output.text.contains("food"), "Console output should show the command's result: %s" % m.console._output.text)
	await screenshot("console")
	m.console.set_open(false)
	check(not m.controller.enabled, "Closing the console restores the controller as it was (off in scenarios)")
	check(d.vitals.food.value < 60.0 and d.vitals.food.value > 59.0, "setvital should have set food (%.2f)" % d.vitals.food.value)

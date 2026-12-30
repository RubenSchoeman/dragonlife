class_name ProbeScenario
extends Scenario
## Base of a scenario saved from a live-game probe (MCP `game_save_scenario`,
## tools/mcp/probe_scenario.py; docs/design/test_bridge.md). It replays the
## probe's requests the way the bridge (TestBridge) ran them: console
## commands, keys pressed through the InputMap (the PlayerController reads
## them, so a ProbeScenario does not call `dragon()`), camera turns, ticks
## with an `until` Expression, and Expressions over main, session, world,
## dragon, body and tree.

## Actions held pressed (InputMap names -> true).
var _held := {}


## Waits until the player's body is in loaded terrain, as `game_start` does
## before the probe's first request; checks that it got there.
func wait_until_ready(timeout: float = 60.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	var ok := false
	while Time.get_ticks_msec() < deadline:
		var b := main().session.local_body if main() != null and main().session != null else null
		if b != null and b.is_inside_tree() and b.is_terrain_ready():
			ok = true
			break
		await get_tree().physics_frame
	check(ok, "The player is in loaded terrain within %.0f s" % timeout)
	return ok


## A debug-console command; returns its answer.
func cmd(line: String) -> String:
	return DebugConsole.execute(line)


## Presses and lets go of keys and turns the camera (`look` = [yaw, pitch]
## in radians, pitch 0 = level; empty = leave it), as the bridge's `input`.
## With `ticks` > 0 the pressed keys are held that long, then let go.
func keys(press: Array = [], release: Array = [], release_all: bool = false, look: Array = [],
		ticks: int = 0) -> void:
	TestBridge.keys_driven = true
	if release_all:
		release_keys()
	for a: String in release:
		Input.action_release(a)
		_held.erase(a)
	for a: String in press:
		check(InputMap.has_action(a), "%s is an InputMap action" % a)
		Input.action_press(a)
		_held[a] = true
	if look.size() == 2:
		var cam: DragonCamera = main().controller.camera
		cam.yaw = wrapf(float(look[0]), -PI, PI)
		cam.pitch = DragonCamera.REST_PITCH + float(look[1])
	if ticks > 0:
		await step(ticks)
		for a: String in press:
			Input.action_release(a)
			_held.erase(a)


func release_keys() -> void:
	for a: String in _held:
		Input.action_release(a)
	_held.clear()


## Lets `ticks` physics ticks run, stopping early once `until` is true
## (checked after each tick but the first, as the bridge's `step`). True
## when `until` became true; without `until`, true.
func step(ticks: int, until: String = "") -> bool:
	var e: Expression = null
	if not until.is_empty():
		e = _parse(until)
		if e == null:
			return false
	for i in ticks:
		await get_tree().physics_frame
		if e != null and i > 0 and bool(_run(e, until)):
			return true
	await get_tree().process_frame
	return e == null or bool(_run(e, until))


## The value of an Expression over main, session, world, dragon, body and tree.
func eval_expr(text: String) -> Variant:
	var e := _parse(text)
	return _run(e, text) if e != null else null


func _parse(text: String) -> Expression:
	var e := Expression.new()
	if e.parse(text, TestBridge.INPUT_NAMES) != OK:
		check(false, "Parse %s: %s" % [text, e.get_error_text()])
		return null
	return e


func _run(e: Expression, text: String) -> Variant:
	var v: Variant = e.execute(TestBridge.expression_inputs(), TestBridge, false)
	if e.has_execute_failed():
		check(false, "Execute %s: %s" % [text, e.get_error_text()])
		return null
	return v

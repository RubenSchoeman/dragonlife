extends GutTest


func test_cmd_takes_its_line_and_echoes_the_id() -> void:
	var r := BridgeRequest.parse('{"id": 7, "op": "cmd", "line": "help"}')
	assert_true(r.is_valid(), r.error)
	assert_eq(r.op, "cmd")
	assert_eq(r.text, "help")
	assert_eq(r.id, 7)
	assert_true(r.id is int)


func test_defaults() -> void:
	assert_eq(BridgeRequest.parse('{"op": "step"}').ticks, 1)
	assert_eq(BridgeRequest.parse('{"op": "state"}').radius, BridgeRequest.DEFAULT_RADIUS)
	assert_eq(BridgeRequest.parse('{"op": "shot"}').size, Vector2i(640, 360))
	assert_null(BridgeRequest.parse('{"op": "ping"}').id)


func test_whole_float_counts_as_int() -> void:
	var r := BridgeRequest.parse('{"op": "step", "n": 60.0}')
	assert_true(r.is_valid(), r.error)
	assert_eq(r.ticks, 60)


func test_bad_json_and_shapes_are_errors() -> void:
	assert_string_contains(BridgeRequest.parse("{oops").error, "Not JSON")
	assert_string_contains(BridgeRequest.parse("[1, 2]").error, "JSON object")
	assert_string_contains(BridgeRequest.parse('{"id": 1}').error, "Missing \"op\"")
	assert_string_contains(BridgeRequest.parse('{"op": "fly"}').error, "Unknown op")


func test_bad_arguments_are_errors() -> void:
	assert_false(BridgeRequest.parse('{"op": "cmd"}').is_valid())
	assert_false(BridgeRequest.parse('{"op": "cmd", "line": "  "}').is_valid())
	assert_false(BridgeRequest.parse('{"op": "eval", "expr": 3}').is_valid())
	assert_false(BridgeRequest.parse('{"op": "step", "n": 1.5}').is_valid())
	assert_false(BridgeRequest.parse('{"op": "step", "n": 0}').is_valid())
	assert_false(BridgeRequest.parse('{"op": "step", "n": 99999999}').is_valid())
	assert_false(BridgeRequest.parse('{"op": "step", "n": "60"}').is_valid())
	assert_false(BridgeRequest.parse('{"op": "state", "radius": -1}').is_valid())
	assert_false(BridgeRequest.parse('{"op": "shot", "w": 4}').is_valid())


func test_an_invalid_request_keeps_its_id() -> void:
	assert_eq(BridgeRequest.parse('{"id": "a", "op": "step", "n": -2}').id, "a")


func test_replies_are_one_json_line() -> void:
	var ok: Dictionary = JSON.parse_string(BridgeRequest.reply(3, {"x": 1}))
	assert_eq(ok, {"id": 3.0, "ok": true, "result": {"x": 1.0}})
	var line := BridgeRequest.error_reply("q", "bad\nthing")
	assert_false(line.contains("\n"))
	var err: Dictionary = JSON.parse_string(line)
	assert_eq(err["ok"], false)
	assert_eq(err["error"], "bad\nthing")


func test_step_until_and_state() -> void:
	var r := BridgeRequest.parse('{"op": "step", "n": 600, "until": "dragon.is_grounded()", "state": true}')
	assert_true(r.is_valid(), r.error)
	assert_eq(r.ticks, 600)
	assert_eq(r.until, "dragon.is_grounded()")
	assert_eq(r.state_radius, BridgeRequest.DEFAULT_RADIUS)
	assert_eq(BridgeRequest.parse('{"op": "step", "state": 20}').state_radius, 20.0)
	assert_eq(BridgeRequest.parse('{"op": "step"}').state_radius, 0.0)
	assert_eq(BridgeRequest.parse('{"op": "step"}').until, "")
	assert_string_contains(BridgeRequest.parse('{"op": "step", "until": ""}').error, "until")


func test_input_press_hold_release_look() -> void:
	var r := BridgeRequest.parse('{"op": "input", "press": ["move_forward", "sprint"], "n": 120}')
	assert_true(r.is_valid(), r.error)
	assert_eq(r.press, ["move_forward", "sprint"] as Array[String])
	assert_eq(r.ticks, 120)
	var one := BridgeRequest.parse('{"op": "input", "press": "flap"}')
	assert_eq(one.press, ["flap"] as Array[String])
	assert_eq(one.ticks, 0)  # held until let go
	var look := BridgeRequest.parse('{"op": "input", "look": [1.5, -0.2]}')
	assert_true(look.is_valid(), look.error)
	assert_true(look.has_look)
	assert_eq(look.look, Vector2(1.5, -0.2))
	assert_true(BridgeRequest.parse('{"op": "input", "release_all": true}').release_all)
	assert_eq(BridgeRequest.parse('{"op": "input", "release": ["flap"]}').release, ["flap"] as Array[String])


func test_input_errors() -> void:
	assert_string_contains(BridgeRequest.parse('{"op": "input"}').error, "needs")
	assert_string_contains(BridgeRequest.parse('{"op": "input", "press": [1]}').error, "action names")
	assert_string_contains(BridgeRequest.parse('{"op": "input", "look": [1]}').error, "look")
	assert_string_contains(BridgeRequest.parse('{"op": "input", "release": ["flap"], "n": 10}').error, "press")

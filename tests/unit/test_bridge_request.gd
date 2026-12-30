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

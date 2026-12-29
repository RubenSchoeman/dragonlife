class_name BridgeRequest
extends RefCounted
## One request to the live-game bridge (TestBridge, docs/design/test_bridge.md):
## a JSON line `{"id": .., "op": "..", ...}`. `parse` checks it and fills in
## the defaults; `reply` / `error_reply` make the JSON line sent back.
## No scene tree here, so it is unit-tested headless.

const OPS: Array[String] = ["ping", "cmd", "state", "step", "eval", "shot", "log", "quit"]
## The most physics ticks one `step` may wait (10 minutes of game time).
const MAX_STEP := 36000
const DEFAULT_RADIUS := 60.0
const MAX_RADIUS := 2000.0
const DEFAULT_SHOT := Vector2i(640, 360)
const MAX_SHOT := Vector2i(3840, 2160)

## Echoed back in the reply; any JSON value (null when not given).
var id: Variant = null
var op := ""
## Empty when the request is valid.
var error := ""
## `cmd`: the console line. `eval`: the expression.
var text := ""
## `step`: physics ticks to wait.
var ticks := 1
## `state`: metres around the player to list entities in.
var radius := DEFAULT_RADIUS
## `shot`: the saved picture's size.
var size := DEFAULT_SHOT


static func parse(line: String) -> BridgeRequest:
	var r := BridgeRequest.new()
	var json := JSON.new()
	if json.parse(line.strip_edges()) != OK:
		r.error = "Not JSON: %s" % json.get_error_message()
		return r
	if not json.data is Dictionary:
		r.error = "A request is a JSON object"
		return r
	var d: Dictionary = json.data
	r.id = d.get("id", null)
	if r.id is float and r.id == floorf(r.id) and absf(r.id) < 1e15:
		r.id = int(r.id)  # JSON numbers parse as floats; give back 7, not 7.0
	if not d.get("op", null) is String:
		r.error = "Missing \"op\" (one of %s)" % ", ".join(OPS)
		return r
	r.op = d["op"]
	if not r.op in OPS:
		r.error = "Unknown op \"%s\" (one of %s)" % [r.op, ", ".join(OPS)]
		return r
	match r.op:
		"cmd":
			r.text = _string(r, d, "line")
		"eval":
			r.text = _string(r, d, "expr")
		"step":
			r.ticks = _int(r, d, "n", 1, 1, MAX_STEP)
		"state":
			r.radius = _number(r, d, "radius", DEFAULT_RADIUS, 0.0, MAX_RADIUS)
		"shot":
			r.size = Vector2i(_int(r, d, "w", DEFAULT_SHOT.x, 16, MAX_SHOT.x),
					_int(r, d, "h", DEFAULT_SHOT.y, 16, MAX_SHOT.y))
	return r


func is_valid() -> bool:
	return error.is_empty()


static func reply(p_id: Variant, result: Variant) -> String:
	return JSON.stringify({"id": p_id, "ok": true, "result": result})


static func error_reply(p_id: Variant, message: String) -> String:
	return JSON.stringify({"id": p_id, "ok": false, "error": message})


static func _string(r: BridgeRequest, d: Dictionary, key: String) -> String:
	var v: Variant = d.get(key, null)
	if not v is String or (v as String).strip_edges().is_empty():
		_fail(r, "\"%s\" needs a non-empty string \"%s\"" % [r.op, key])
		return ""
	return v


## JSON numbers arrive as floats; a whole float counts as an int.
static func _int(r: BridgeRequest, d: Dictionary, key: String, default: int, lo: int, hi: int) -> int:
	if not d.has(key):
		return default
	var v: Variant = d[key]
	if not (v is float or v is int) or float(v) != floorf(float(v)):
		_fail(r, "\"%s\" must be a whole number" % key)
		return default
	if int(v) < lo or int(v) > hi:
		_fail(r, "\"%s\" must be from %d to %d" % [key, lo, hi])
		return default
	return int(v)


static func _number(r: BridgeRequest, d: Dictionary, key: String, default: float, lo: float, hi: float) -> float:
	if not d.has(key):
		return default
	var v: Variant = d[key]
	if not (v is float or v is int) or float(v) <= lo or float(v) > hi:
		_fail(r, "\"%s\" must be a number above %s, at most %s" % [key, lo, hi])
		return default
	return float(v)


static func _fail(r: BridgeRequest, message: String) -> void:
	if r.error.is_empty():
		r.error = message

class_name BridgeRequest
extends RefCounted
## One request to the live-game bridge (TestBridge, docs/design/test_bridge.md):
## a JSON line `{"id": .., "op": "..", ...}`. `parse` checks it and fills in
## the defaults; `reply` / `error_reply` make the JSON line sent back.
## No scene tree here, so it is unit-tested headless.

const OPS: Array[String] = ["ping", "cmd", "state", "step", "input", "eval", "shot", "log", "quit"]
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
## `step`: stop early once this Expression (inputs as `eval`) is true.
var until := ""
## `step`, `input`: also answer with the state within this radius (0: no).
var state_radius := 0.0
## `input`: InputMap actions to press and to let go (held until let go, or
## for `ticks` when `ticks` > 0; checked against the InputMap by TestBridge).
var press: Array[String] = []
var release: Array[String] = []
## `input`: let go of every action the bridge holds first.
var release_all := false
## `input`: the camera's look (yaw, pitch from the rest, rad), when `has_look`.
var look := Vector2.ZERO
var has_look := false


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
			if d.has("until"):
				r.until = _string(r, d, "until")
			r.state_radius = _state(r, d)
		"input":
			r.ticks = _int(r, d, "n", 0, 0, MAX_STEP)
			r.press = _names(r, d, "press")
			r.release = _names(r, d, "release")
			r.release_all = d.get("release_all", false) == true
			if d.has("look"):
				var v: Variant = d["look"]
				if v is Array and (v as Array).size() == 2 and (v[0] is float or v[0] is int) and (v[1] is float or v[1] is int):
					r.look = Vector2(float(v[0]), float(v[1]))
					r.has_look = true
				else:
					_fail(r, "\"look\" must be [yaw, pitch] in radians")
			if r.press.is_empty() and r.release.is_empty() and not r.release_all and not r.has_look:
				_fail(r, "\"input\" needs \"press\", \"release\", \"release_all\" or \"look\"")
			if r.ticks > 0 and r.press.is_empty():
				_fail(r, "\"n\" holds the pressed actions that long: give \"press\" too")
			r.state_radius = _state(r, d)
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


## A list of action names (a single string counts as one).
static func _names(r: BridgeRequest, d: Dictionary, key: String) -> Array[String]:
	var out: Array[String] = []
	if not d.has(key):
		return out
	var v: Variant = d[key]
	if v is String:
		v = [v]
	if not v is Array:
		_fail(r, "\"%s\" must be a list of action names" % key)
		return out
	for x: Variant in v:
		if not x is String or (x as String).is_empty():
			_fail(r, "\"%s\" must be a list of action names" % key)
			return []
		out.append(x)
	return out


## "state": true (the default radius) or a radius; absent or false: 0.
static func _state(r: BridgeRequest, d: Dictionary) -> float:
	var v: Variant = d.get("state", false)
	if v is bool:
		return DEFAULT_RADIUS if v else 0.0
	return _number(r, d, "state", 0.0, 0.0, MAX_RADIUS)


static func _fail(r: BridgeRequest, message: String) -> void:
	if r.error.is_empty():
		r.error = message

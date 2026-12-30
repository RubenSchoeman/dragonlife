extends Node
## Autoload `TestBridge`: a live-game bridge for Claude and other tools
## (docs/design/test_bridge.md). Inert unless the game is started with
## `-- --bridge[=port]` (default 24600). It listens on 127.0.0.1 only, reads
## line-delimited JSON requests `{"id": .., "op": "..", ...}` (BridgeRequest)
## and answers one JSON line each, in order per connection. Everything runs
## on the main thread (`_process` polls the sockets), so commands see the
## game exactly as the debug console does.
## Ops: ping, cmd, state, step, input, eval (debug builds), shot (windowed),
## log, quit. With `--lockstep` too, the game stands paused between requests
## once it is ready, and runs only for a `step` or a held `input`: with
## `--fixed-fps 60` (tools/game.sh --fast) game time then runs as fast as
## the CPU allows without racing on while nobody asks.

const DEFAULT_PORT := 24600
## A request line longer than this closes the connection.
const MAX_LINE := 1 << 20

var port := 0
var _server: TCPServer
var _clients: Array[BridgeConnection] = []
var _log: BridgeLog
var _shots := 0
## The game stands paused between requests (`--lockstep`).
var lockstep := false
## Actions the bridge holds pressed (InputMap names -> true).
var _held := {}
## Requests running ticks now (lockstep unpauses for them).
var _running := 0
var _was_ready := false
## Frame cap while paused in lockstep (so a --fixed-fps game does not spin).
const IDLE_FPS := 60


func _ready() -> void:
	var args := Cmdline.user_args()
	if not args.has("bridge"):
		set_process(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	port = DEFAULT_PORT if args["bridge"] == "true" else int(args["bridge"])
	_log = BridgeLog.new()
	OS.add_logger(_log)
	_server = TCPServer.new()
	var err := _server.listen(port, "127.0.0.1")
	if err != OK:
		push_error("[bridge] cannot listen on 127.0.0.1:%d (error %d)" % [port, err])
		_server = null
		set_process(false)
		return
	lockstep = args.has("lockstep")
	print("[bridge] listening on 127.0.0.1:%d%s" % [port, " (lockstep)" if lockstep else ""])


func is_active() -> bool:
	return _server != null


## A ProbeScenario (a probe saved as a scenario) presses keys as the bridge
## does, so the PlayerController counts the mouse as captured for it too.
var keys_driven := false


## The PlayerController reads bite and claw without a captured mouse.
func counts_mouse_captured() -> bool:
	return is_active() or keys_driven


func _process(_delta: float) -> void:
	while _server.is_connection_available():
		var c := BridgeConnection.new()
		c.peer = _server.take_connection()
		_clients.append(c)
	for c in _clients.duplicate():
		_poll(c)
	if lockstep and _running == 0:
		if not _was_ready:
			_was_ready = _ping()["ready"]
		if _was_ready and not get_tree().paused:
			get_tree().paused = true
			Engine.max_fps = IDLE_FPS


func _poll(c: BridgeConnection) -> void:
	c.peer.poll()
	var status := c.peer.get_status()
	if status != StreamPeerTCP.STATUS_CONNECTED:
		if status != StreamPeerTCP.STATUS_CONNECTING:
			_clients.erase(c)
		return
	var available := c.peer.get_available_bytes()
	if available > 0:
		var got := c.peer.get_data(available)
		if got[0] == OK:
			c.buffer.append_array(got[1])
	if c.buffer.size() > MAX_LINE:
		c.peer.disconnect_from_host()
		_clients.erase(c)
		return
	if c.busy:
		return
	var nl := c.buffer.find(10)
	if nl == -1:
		return
	var line := c.buffer.slice(0, nl).get_string_from_utf8()
	c.buffer = c.buffer.slice(nl + 1)
	if line.strip_edges().is_empty():
		return
	_serve(c, line)


## Runs one request (may wait for ticks or a drawn frame) and answers it.
func _serve(c: BridgeConnection, line: String) -> void:
	c.busy = true
	var r := BridgeRequest.parse(line)
	var answer: String
	if not r.is_valid():
		answer = BridgeRequest.error_reply(r.id, r.error)
	else:
		var out: Dictionary = await _run(r)
		if out.has("error"):
			answer = BridgeRequest.error_reply(r.id, out["error"])
		else:
			answer = BridgeRequest.reply(r.id, out["result"])
	c.busy = false
	if c.peer.get_status() == StreamPeerTCP.STATUS_CONNECTED:
		c.peer.put_data((answer + "\n").to_utf8_buffer())
	if r.op == "quit" and r.is_valid():
		_quit.call_deferred()


## {"result": ..} or {"error": ".."}.
func _run(r: BridgeRequest) -> Dictionary:
	match r.op:
		"ping":
			return {"result": _ping()}
		"cmd":
			return {"result": DebugConsole.execute(r.text)}
		"state":
			return {"result": StateDump.of_session(_session(), r.radius)}
		"step":
			var until: Expression = null
			if not r.until.is_empty():
				until = _expression(r.until)
				if until == null:
					return {"error": "Parse: %s" % _parse_error}
			var out: Dictionary = await _advance(r.ticks, until)
			if out.has("error"):
				return out
			return {"result": _with_state(out, r)}
		"input":
			return await _hold_input(r)
		"eval":
			return _eval(r.text)
		"shot":
			return await _shot(r.size)
		"log":
			return {"result": {"lines": _log.take(), "dropped": _log.dropped}}
		"quit":
			_release_all()
			return {"result": "Quitting"}
	return {"error": "Unhandled op %s" % r.op}


## `ready` = the local player's body is in a loaded world (state is useful);
## on a dedicated server (no player of its own): its world exists.
## `role` = singleplayer, host, client or dedicated.
func _ping() -> Dictionary:
	var s := _session()
	var b := s.local_body if s != null else null
	var dedicated := s != null and s.config != null and not s.config.has_local_player()
	var ready := s.world != null if dedicated else (b != null and b.is_inside_tree() and b.is_terrain_ready())
	return {"port": port, "headless": DisplayServer.get_name() == "headless",
			"debug": OS.is_debug_build(), "game": s != null, "ready": ready,
			"role": s.config.mode_name() if s != null and s.config != null else "",
			"physics_frame": Engine.get_physics_frames()}


## An Expression with `main`, `session`, `world`, `dragon`, `body` and
## `tree` as inputs, run on this node.
func _eval(text: String) -> Dictionary:
	if not OS.is_debug_build():
		return {"error": "eval works in debug builds only"}
	var e := _expression(text)
	if e == null:
		return {"error": "Parse: %s" % _parse_error}
	var v: Variant = e.execute(expression_inputs(), self, false)
	if e.has_execute_failed():
		return {"error": "Execute: %s" % e.get_error_text()}
	return {"result": _jsonable(v)}


const INPUT_NAMES: PackedStringArray = ["main", "session", "world", "dragon", "body", "tree"]
var _parse_error := ""


## A parsed Expression over INPUT_NAMES, or null (`_parse_error` says why).
func _expression(text: String) -> Expression:
	if not OS.is_debug_build():
		_parse_error = "expressions work in debug builds only"
		return null
	var e := Expression.new()
	if e.parse(text, INPUT_NAMES) != OK:
		_parse_error = e.get_error_text()
		return null
	return e


## The values of INPUT_NAMES in the running game (ProbeScenario uses them too).
func expression_inputs() -> Array:
	var s := _session()
	return [get_tree().current_scene as Main, s, s.world if s != null else null,
			s.local_dragon if s != null else null, s.local_body if s != null else null, get_tree()]


## Lets `n` physics ticks run (unpaused in lockstep), stopping early once
## `until` is true. {physics_frames, tick, ticks[, until_met]} or {error}.
func _advance(n: int, until: Expression = null) -> Dictionary:
	_running += 1
	if lockstep:
		get_tree().paused = false
		Engine.max_fps = 0
	var start := Engine.get_physics_frames()
	var tick0 := _session().tick if _session() != null else 0
	var met := false
	var failed := ""
	for i in n:
		await get_tree().physics_frame
		if until != null and i > 0:
			# The signal comes before a tick's nodes run: the last tick is done.
			var v: Variant = until.execute(expression_inputs(), self, false)
			if until.has_execute_failed():
				failed = until.get_error_text()
				break
			if v:
				met = true
				break
	# After the next process frame the last tick has run too.
	await get_tree().process_frame
	if until != null and not met and failed.is_empty():
		var v: Variant = until.execute(expression_inputs(), self, false)
		met = not until.has_execute_failed() and bool(v)
	_running -= 1
	if not failed.is_empty():
		return {"error": "Execute (until): %s" % failed}
	var out := {"physics_frames": Engine.get_physics_frames() - start,
			"tick": _session().tick if _session() != null else 0,
			"ticks": (_session().tick if _session() != null else 0) - tick0}
	if until != null:
		out["until_met"] = met
	return out


func _with_state(out: Dictionary, r: BridgeRequest) -> Dictionary:
	if r.state_radius > 0.0:
		out["state"] = StateDump.of_session(_session(), r.state_radius)
	return out


## Presses and lets go of InputMap actions as a player's keys (the
## PlayerController reads them), turns the camera, and holds the pressed
## ones for `n` ticks when `n` > 0.
func _hold_input(r: BridgeRequest) -> Dictionary:
	for a in r.press + r.release:
		if not InputMap.has_action(a):
			return {"error": "Unknown action \"%s\" (see project.godot [input])" % a}
	if r.release_all:
		_release_all()
	for a in r.release:
		Input.action_release(a)
		_held.erase(a)
	for a in r.press:
		Input.action_press(a)
		_held[a] = true
	if r.has_look:
		var main := get_tree().current_scene as Main
		var cam: DragonCamera = main.controller.camera if main != null and main.controller != null else null
		if cam == null:
			return {"error": "No player camera to turn"}
		cam.yaw = wrapf(r.look.x, -PI, PI)
		cam.pitch = DragonCamera.REST_PITCH + r.look.y
	var out := {}
	if r.ticks > 0:
		out = await _advance(r.ticks)
		for a in r.press:
			Input.action_release(a)
			_held.erase(a)
	out["held"] = _held.keys()
	return {"result": _with_state(out, r)}


func _release_all() -> void:
	for a: String in _held:
		Input.action_release(a)
	_held.clear()


## Saves the drawn picture, scaled to `size`, as a PNG under out/bridge/.
func _shot(size: Vector2i) -> Dictionary:
	if DisplayServer.get_name() == "headless":
		return {"error": "shot needs a window (start the game with --windowed)"}
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null:
		return {"error": "No picture to capture"}
	image.resize(size.x, size.y, Image.INTERPOLATE_BILINEAR)
	var dir := ProjectSettings.globalize_path("res://out/bridge")
	DirAccess.make_dir_recursive_absolute(dir)
	_shots += 1
	var path := dir.path_join("shot_%d_%03d.png" % [port, _shots % 1000])
	var err := image.save_png(path)
	if err != OK:
		return {"error": "Could not save %s (error %d)" % [path, err]}
	return {"result": {"path": path, "w": size.x, "h": size.y}}


func _quit() -> void:
	DebugConsole.execute("quit")


func _session() -> Session:
	var main := get_tree().current_scene as Main
	return main.session if main != null and is_instance_valid(main.session) else null


## Values JSON can carry; objects become their string form.
static func _jsonable(v: Variant) -> Variant:
	match typeof(v):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING:
			return v
		TYPE_STRING_NAME, TYPE_NODE_PATH:
			return str(v)
		TYPE_VECTOR2, TYPE_VECTOR2I:
			return [v.x, v.y]
		TYPE_VECTOR3, TYPE_VECTOR3I:
			return [v.x, v.y, v.z]
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_INT32_ARRAY, \
				TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_VECTOR3_ARRAY:
			var out := []
			for x in v:
				out.append(_jsonable(x))
			return out
		TYPE_DICTIONARY:
			var d := {}
			for k in v:
				d[str(k)] = _jsonable(v[k])
			return d
	return str(v)

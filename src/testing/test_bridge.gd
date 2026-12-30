extends Node
## Autoload `TestBridge`: a live-game bridge for Claude and other tools
## (docs/design/test_bridge.md). Inert unless the game is started with
## `-- --bridge[=port]` (default 24600). It listens on 127.0.0.1 only, reads
## line-delimited JSON requests `{"id": .., "op": "..", ...}` (BridgeRequest)
## and answers one JSON line each, in order per connection. Everything runs
## on the main thread (`_process` polls the sockets), so commands see the
## game exactly as the debug console does.
## Ops: ping, cmd, state, step, eval (debug builds), shot (windowed), log, quit.

const DEFAULT_PORT := 24600
## A request line longer than this closes the connection.
const MAX_LINE := 1 << 20

var port := 0
var _server: TCPServer
var _clients: Array[BridgeConnection] = []
var _log: BridgeLog
var _shots := 0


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
	print("[bridge] listening on 127.0.0.1:%d" % port)


func is_active() -> bool:
	return _server != null


func _process(_delta: float) -> void:
	while _server.is_connection_available():
		var c := BridgeConnection.new()
		c.peer = _server.take_connection()
		_clients.append(c)
	for c in _clients.duplicate():
		_poll(c)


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
			var start := Engine.get_physics_frames()
			var tick0 := _session().tick if _session() != null else 0
			for i in r.ticks:
				await get_tree().physics_frame
			# The signal comes before the tick's nodes run; after the next
			# process frame the last tick has run too.
			await get_tree().process_frame
			return {"result": {"physics_frames": Engine.get_physics_frames() - start,
					"tick": _session().tick if _session() != null else 0,
					"ticks": (_session().tick if _session() != null else 0) - tick0}}
		"eval":
			return _eval(r.text)
		"shot":
			return await _shot(r.size)
		"log":
			return {"result": {"lines": _log.take(), "dropped": _log.dropped}}
		"quit":
			return {"result": "Quitting"}
	return {"error": "Unhandled op %s" % r.op}


## `ready` = the local player's body is in a loaded world (state is useful).
func _ping() -> Dictionary:
	var s := _session()
	var b := s.local_body if s != null else null
	return {"port": port, "headless": DisplayServer.get_name() == "headless",
			"debug": OS.is_debug_build(), "game": s != null,
			"ready": b != null and b.is_inside_tree() and b.is_terrain_ready(),
			"physics_frame": Engine.get_physics_frames()}


## An Expression with `main`, `session`, `world`, `dragon`, `body` and
## `tree` as inputs, run on this node.
func _eval(text: String) -> Dictionary:
	if not OS.is_debug_build():
		return {"error": "eval works in debug builds only"}
	var main := get_tree().current_scene as Main
	var s := _session()
	var names := PackedStringArray(["main", "session", "world", "dragon", "body", "tree"])
	var values := [main, s, s.world if s != null else null, s.local_dragon if s != null else null,
			s.local_body if s != null else null, get_tree()]
	var e := Expression.new()
	if e.parse(text, names) != OK:
		return {"error": "Parse: %s" % e.get_error_text()}
	var v: Variant = e.execute(values, self, false)
	if e.has_execute_failed():
		return {"error": "Execute: %s" % e.get_error_text()}
	return {"result": _jsonable(v)}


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

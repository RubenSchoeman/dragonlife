class_name NestService
extends Node
## The nests players built (`Session.nesting`, at /root/Main/Session/Nesting
## on every machine: its RPCs need the same path). The server decides what
## exists and saves it; clients hold a copy of the whole list (there are
## few) and draw it. Also the `nest` key of this machine's player: a tap
## shows what the spot is like as a nesting place, a hold builds.
## See docs/design/nesting.md.

signal changed

## Holding the nest key this long builds (s).
const HOLD_SECONDS := 1.5
## The report stays on the HUD this long (s).
const MESSAGE_SECONDS := 8.0

var session: Session
## id -> BuiltNest
var nests := {}
## What the HUD shows about nesting (empty = nothing) and until when (ms).
var message := PackedStringArray()
var message_until := 0
## Server: builds made and refused (tests, console).
var built := 0
var refused := 0
var last_refusal := ""

var _next_id := 1
var _held := 0.0
var _asked := false
var _parent: Node3D
## id -> NestModel
var _models := {}


func _init(p_session: Session = null) -> void:
	session = p_session


## The world exists: draw what is known.
func start(world: World) -> void:
	if World.has_visuals():
		_parent = Node3D.new()
		_parent.name = "BuiltNests"
		world.add_child(_parent)
	_redraw()


func _physics_process(delta: float) -> void:
	var d := session.local_dragon
	if d == null or session.world == null:
		return
	if not d.input.nest:
		_held = 0.0
		_asked = false
		return
	if _held == 0.0:
		show_report(d)
	_held += delta
	if _held >= HOLD_SECONDS and not _asked:
		_asked = true
		if session.is_server():
			say(try_build(multiplayer.get_unique_id()))
		else:
			request_nest.rpc_id(1)


## Puts lines on the HUD for a while.
func say(lines: PackedStringArray) -> void:
	message = lines
	message_until = Time.get_ticks_msec() + int(MESSAGE_SECONDS * 1000.0)


## What the HUD should show now.
func current_message() -> PackedStringArray:
	return message if Time.get_ticks_msec() < message_until else PackedStringArray()


## The spot under `d` as a nesting place for its species, on the HUD.
func show_report(d: Dragon) -> void:
	var def := NestDef.of(d.species.id)
	if def == null:
		say(PackedStringArray(["%ss build no nests" % d.species.display_name]))
		return
	var lines := NestRules.report(def, d.species, survey(def, d.global_position))
	var text := NestRules.describe(lines)
	var why := NestRules.builder_refusal(d.stage, d.is_dead(), d.motion.mode == DragonMode.GROUND, false)
	if why != "":
		text.append(why + ".")
	elif NestRules.is_buildable(lines):
		text.append("Hold the nest key to build here.")
	say(text)


## Measures `pos` for a species' wishes (any machine).
func survey(def: NestDef, pos: Vector3) -> NestSurvey:
	var world := session.world
	return NestSurvey.measure(world.shape, world.biomes, world.terrain_sdf, pos, NestRules.search_reach(def))


## The nest of a player (by name), or null.
func nest_of(owner: String) -> BuiltNest:
	for n: BuiltNest in nests.values():
		if n.owner == owner:
			return n
	return null


## Why no nest may stand at `pos` because of the nests round it ("" = it
## may). The builder's own nest does not count: it is given up.
func spacing_refusal(pos: Vector3, owner: String) -> String:
	for n: BuiltNest in nests.values():
		if n.owner != owner and n.position.distance_to(pos) < NestRules.SPACING:
			return "Too close to %s's nest" % n.owner
	for species: DragonDef in ContentRegistry.all("dragons"):
		var site := session.world.nests.ground_of(species)
		if site != Vector3.INF and site.distance_to(pos) < NestRules.SPACING:
			return "Too close to the %ss' nest" % species.display_name.to_lower()
	return ""


## Server: the player `peer` builds a nest where its dragon stands, if it
## may. Returns what to tell it.
func try_build(peer: int) -> PackedStringArray:
	var player: NetPlayer = session.players.get(peer)
	if player == null or not session.is_server():
		return PackedStringArray(["Only the server builds nests"])
	var d := player.dragon
	var def := NestDef.of(d.species.id)
	var why := ""
	var lines: Array[Dictionary] = []
	var s: NestSurvey = null
	if def == null:
		why = "%ss build no nests" % d.species.display_name
	else:
		why = NestRules.builder_refusal(d.stage, d.is_dead(), d.motion.mode == DragonMode.GROUND, player.carried_item != 0 or player.held_creature != 0)
	if why == "":
		s = survey(def, d.global_position)
		lines = NestRules.report(def, d.species, s)
		if not NestRules.is_buildable(lines):
			var text := NestRules.describe(lines)
			_refused(text[text.size() - 1])
			return text
		why = spacing_refusal(s.position, player.player_name)
	if why != "":
		_refused(why)
		return PackedStringArray([why + "."])
	var had := nest_of(player.player_name)
	var nest := add(player.player_name, d.species.id, s.position, d.motion.yaw, NestRules.quality(lines))
	return PackedStringArray(["You built a nest here (%d %%).%s" % [roundi(nest.quality * 100.0), " Your old nest is given up." if had != null else ""]])


func _refused(why: String) -> void:
	refused += 1
	last_refusal = why


## Server: a new nest for `owner` (any older one of its is removed), told to
## every client.
func add(owner: String, species: StringName, pos: Vector3, yaw: float, quality: float) -> BuiltNest:
	for old: BuiltNest in nests.values():
		if old.owner == owner:
			nests.erase(old.id)
	var n := BuiltNest.new()
	n.id = _next_id
	_next_id += 1
	n.owner = owner
	n.species = species
	n.position = pos
	n.yaw = yaw
	n.quality = quality
	var clock := session.world.clock
	n.founded_day = snappedf(clock.seconds / clock.day_length, 0.01)
	nests[n.id] = n
	built += 1
	_changed()
	return n


## Server: takes a nest away.
func remove(id: int) -> bool:
	if not nests.erase(id):
		return false
	_changed()
	return true


func _changed() -> void:
	_redraw()
	changed.emit()
	if session.is_server() and session.config.mode != NetConfig.Mode.SINGLEPLAYER:
		nest_list.rpc(_records())


## Server: tells a client that just joined about every nest.
func send_all(peer: int) -> void:
	nest_list.rpc_id(peer, _records())


func _records() -> Array:
	var out := []
	for n: BuiltNest in nests.values():
		out.append(n.to_record())
	return out


## What goes into nests.json.
func to_save() -> Dictionary:
	var list := []
	for n: BuiltNest in nests.values():
		list.append(n.to_dict())
	return {"next_id": _next_id, "nests": list}


## Server: takes the nests of a loaded save.
func from_save(d: Dictionary) -> void:
	nests.clear()
	_next_id = maxi(int(d.get("next_id", 1)), 1)
	var list: Variant = d.get("nests", [])
	if list is Array:
		for e: Variant in list:
			var n := BuiltNest.from_dict(e) if e is Dictionary else null
			if n != null:
				nests[n.id] = n
				_next_id = maxi(_next_id, n.id + 1)
	_redraw()


@rpc("any_peer", "call_remote", "reliable")
func request_nest() -> void:
	if session.is_server():
		var peer := multiplayer.get_remote_sender_id()
		nest_answer.rpc_id(peer, try_build(peer))


## Client: what came of asking to build.
@rpc("authority", "call_remote", "reliable")
func nest_answer(lines: PackedStringArray) -> void:
	say(lines)


## Client: every nest there is.
@rpc("authority", "call_remote", "reliable")
func nest_list(records: Array) -> void:
	nests.clear()
	for r: Variant in records:
		var n := BuiltNest.from_record(r) if r is Array else null
		if n != null:
			nests[n.id] = n
	_redraw()
	changed.emit()


## Height of the floor at (x, z) near the height `near_y`: the nest's
## pieces lie on a burrow's floor, not on the land above it.
func floor_at(x: float, z: float, near_y: float) -> float:
	return NestSurvey.floor_height(session.world.terrain_sdf, Vector3(x, near_y, z))


## The drawn nest of `id` (null where nothing is drawn).
func model_of(id: int) -> NestModel:
	return _models.get(id)


func _redraw() -> void:
	if _parent == null:
		return
	for id: int in _models.keys():
		var n: BuiltNest = nests.get(id)
		var model: NestModel = _models[id]
		if n == null or not n.position.is_equal_approx(model.position):
			model.queue_free()
			_models.erase(id)
	for n: BuiltNest in nests.values():
		if _models.has(n.id) or not DragonDef.exists(n.species):
			continue
		var y := n.position.y
		var model := NestModel.new(DragonDef.load_by_id(n.species), func(x: float, z: float) -> float: return floor_at(x, z, y))
		model.name = "Nest%d" % n.id
		model.position = n.position
		_parent.add_child(model)
		_models[n.id] = model

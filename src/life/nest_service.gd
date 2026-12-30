class_name NestService
extends Node
## The nests players built (`Session.nesting`, at /root/Main/Session/Nesting
## on every machine: its RPCs need the same path). The server decides what
## exists and saves it; clients hold a copy of the whole list (there are
## few) and draw it. Also the `nest` key of this machine's player: a tap
## shows what the spot is like as a nesting place, a hold builds; at its
## own nest a tap shows the nest and a hold lays an egg (BroodService).
## See docs/design/nesting.md.

signal changed

## Tapping the nest key this close to your own nest (m) shows the nest
## instead of the spot.
const OWN_NEST_REPORT := 6.0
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
## Server: things taken into nests (tests, console).
var taken := 0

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
	var t := Time.get_ticks_usec()
	_do_physics_process(delta)
	PerfStats.since(&"nests", t)


func _do_physics_process(delta: float) -> void:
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


## Adds lines under the message still shown (or shows them alone).
func say_more(lines: PackedStringArray) -> void:
	var all := current_message()
	all.append_array(lines)
	say(all)


## What the HUD should show now.
func current_message() -> PackedStringArray:
	return message if Time.get_ticks_msec() < message_until else PackedStringArray()


## The spot under `d` as a nesting place for its species, on the HUD; at
## its own nest, what the nest holds and still wants.
func show_report(d: Dragon) -> void:
	var own := nest_of(d.player_name)
	if own != null and own.position.distance_to(d.global_position) <= OWN_NEST_REPORT:
		say(status(own))
		return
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


## What a nest is like and what it still wants, for the HUD.
func status(n: BuiltNest) -> PackedStringArray:
	var lines := PackedStringArray(["Your nest: place %d %%, comfort %d %%, quality %d %%" % [roundi(n.quality * 100.0),
			roundi(n.comfort() * 100.0), roundi(n.worth() * 100.0)]])
	var me := session.local_dragon.player_name if session.local_dragon != null else n.owner
	if n.has_partner():
		lines.append("You share it with %s." % (n.other_of(me) if n.belongs_to(me) else n.partner))
	var def := NestDef.of(n.species)
	if def != null:
		lines.append_array(NestRules.describe_materials(def, n.materials))
		if n.comfort() < 1.0:
			lines.append("Drop what it wants inside the ring.")
	if n.has_mate():
		lines.append("Your mate guards it.")
	if not n.young.is_empty():
		lines.append("In it: %s." % n.describe_young())
	if n.raised > 0:
		lines.append("Young raised here: %d." % n.raised)
	var clock := session.world.clock if session.world != null else null
	if (n.has_mate() or n.has_partner()) and clock != null:
		var day := clock.seconds / clock.day_length
		if BroodRules.clutch_open(n, day) or day - n.clutch_day >= BroodRules.CLUTCH_WAIT_DAYS:
			lines.append("Hold the nest key to lay an egg.")
		else:
			lines.append("Your next clutch is due on day %.1f." % (n.clutch_day + BroodRules.CLUTCH_WAIT_DAYS))
	return lines


## Measures `pos` for a species' wishes (any machine).
func survey(def: NestDef, pos: Vector3) -> NestSurvey:
	var world := session.world
	var trees := world.ancient_trees()
	return NestSurvey.measure(world.shape, world.biomes, world.terrain_sdf, pos, NestRules.search_reach(def),
			func(p: Vector3) -> StringName:
				var t := trees.covering(p.x, p.z)
				return t.biome if t != null and t.in_crown(p) else &"")


## The nest of a player (by name; its own, or the one it shares as one of
## a pair), or null.
func nest_of(player_name: String) -> BuiltNest:
	for n: BuiltNest in nests.values():
		if n.belongs_to(player_name):
			return n
	return null


## Whether the players (or nest owners) `a` and `b` are one family: the
## same, or the two of a pair.
func same_family(a: String, b: String) -> bool:
	if a == "" or b == "":
		return false
	if a == b:
		return true
	var n := nest_of(a)
	return n != null and n.belongs_to(b)


## Why no nest may stand at `pos` because of the nests round it ("" = it
## may). The builder's own nest does not count: it is given up.
func spacing_refusal(pos: Vector3, owner: String) -> String:
	for n: BuiltNest in nests.values():
		if not n.belongs_to(owner) and n.position.distance_to(pos) < NestRules.SPACING:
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
	var own := nest_of(player.player_name)
	if own != null and own.position.distance_to(d.global_position) <= OWN_NEST_REPORT:
		# At its own nest the key lays an egg (BroodService).
		return session.brood.try_lay(player, own)
	var def := NestDef.of(d.species.id)
	var why := ""
	var lines: Array[Dictionary] = []
	var s: NestSurvey = null
	if def == null:
		why = "%ss build no nests" % d.species.display_name
	else:
		why = NestRules.builder_refusal(d.stage, d.is_dead(), d.motion.mode == DragonMode.GROUND, player.carried_item != 0 or player.held_creature != 0)
	if why == "" and own != null and own.has_partner():
		why = "You share a nest with %s: you cannot build another" % own.other_of(player.player_name)
	if why == "" and own != null and not own.young.is_empty():
		why = "Your nest holds %s: you cannot give it up" % own.describe_young()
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
	session.cue(&"nest_built", s.position)
	return PackedStringArray(["You built a nest here (%d %%).%s" % [roundi(nest.quality * 100.0), " Your old nest is given up." if had != null else ""]])


func _refused(why: String) -> void:
	refused += 1
	last_refusal = why


## Server: a new nest for `owner` (any older one of its is removed), told to
## every client.
func add(owner: String, species: StringName, pos: Vector3, yaw: float, quality: float) -> BuiltNest:
	var mate := {}
	for old: BuiltNest in nests.values():
		if old.owner == owner:
			# Its mate moves with it (MateService takes it to the new nest).
			mate = old.mate
			nests.erase(old.id)
	var n := BuiltNest.new()
	n.mate = mate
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


## Server: a thing let go at `item.position` (a dragon part or a plain
## thing) is taken into the nest whose ring it lies in, if that nest wants
## it: it leaves the world and the nest's count goes up. `giver`: the peer
## told what happened (0 = nobody). Returns the nest, or null.
func take_in(item: FoodItem, giver: int = 0) -> BuiltNest:
	var material := item.material()
	if material == &"" or item.carried_by != 0:
		return null
	for n: BuiltNest in nests.values():
		if not NestRules.inside_ring(n.position, item.position):
			continue
		var what := NestRules.material_name(material).to_lower()
		if not n.take(material):
			tell(giver, PackedStringArray(["This nest wants no more %s." % what]))
			return null
		session.remove_food(item.id)
		taken += 1
		tell(giver, PackedStringArray(["The nest takes the %s: comfort %d %%." % [what, roundi(n.comfort() * 100.0)]]))
		_changed()
		return n
	return null


## Server: adds `count` of `material` to a nest directly (console); how
## many it took.
func give(n: BuiltNest, material: StringName, count: int) -> int:
	var took := 0
	for i in count:
		if not n.take(material):
			break
		took += 1
	if took > 0:
		_changed()
	return took


## Puts lines on the HUD of player `peer` (this machine or a client; 0 =
## nobody). `append`: added under the lines still shown instead of
## replacing them (a level reached at the same moment as other news).
func tell(peer: int, lines: PackedStringArray, append: bool = false) -> void:
	if peer == 0:
		return
	if peer == multiplayer.get_unique_id():
		if append:
			say_more(lines)
		else:
			say(lines)
	elif append:
		nest_answer_more.rpc_id(peer, lines)
	else:
		nest_answer.rpc_id(peer, lines)


## Server: `a` and `b` (player names) become a pair sharing the nest
## `home`, which one of them owns; the other's own nest, if any, is given
## up (its mate goes with it). Tells everyone.
func pair(home: BuiltNest, a: String, b: String) -> void:
	var other := b if home.owner == a else a
	var old := nest_of(other)
	if old != null and old != home:
		nests.erase(old.id)
	home.partner = other
	print("[life] %s and %s are a pair at nest %d" % [home.owner, other, home.id])
	_changed()


## Server: a player leaves the pair it is one of; the nest stays with the
## other (who owns it from now on). False when it shares no nest.
func leave(player_name: String) -> bool:
	var n := nest_of(player_name)
	if n == null or not n.has_partner():
		return false
	if n.owner == player_name:
		var keeper := n.partner
		session.mates.rename_owner(player_name, keeper)
		session.brood.rename_owner(n.id, keeper)
		n.owner = keeper
	n.partner = ""
	print("[life] %s leaves the pair; nest %d stays with %s" % [player_name, n.id, n.owner])
	_changed()
	return true


## Puts lines on the HUD of every player of a nest (by one of them, or the
## owner's name) that is in the game.
func tell_family(player_name: String, lines: PackedStringArray) -> void:
	for peer in family_peers(player_name):
		tell(peer, lines)


## The peers of every player of a nest (by one of them, or the owner's
## name) that is in the game.
func family_peers(player_name: String) -> Array[int]:
	var n := nest_of(player_name)
	var names := n.owners() if n != null else PackedStringArray([player_name])
	var out: Array[int] = []
	for player: NetPlayer in session.players.values():
		if player.player_name in names:
			out.append(player.peer_id)
	return out


## Server: takes a nest away.
func remove(id: int) -> bool:
	if not nests.erase(id):
		return false
	_changed()
	return true


## Server: a nest's record changed (its mate came or died): tells everyone.
func mark_changed() -> void:
	_changed()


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


## Client: more lines under those shown (a level reached).
@rpc("authority", "call_remote", "reliable")
func nest_answer_more(lines: PackedStringArray) -> void:
	say_more(lines)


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
		if n == null or not n.position.is_equal_approx(model.position) or model.materials_hash != n.materials.hash():
			model.queue_free()
			_models.erase(id)
	for n: BuiltNest in nests.values():
		if _models.has(n.id) or not DragonDef.exists(n.species):
			continue
		var y := n.position.y
		var model := NestModel.new(DragonDef.load_by_id(n.species), func(x: float, z: float) -> float: return floor_at(x, z, y), n.materials)
		model.name = "Nest%d" % n.id
		model.position = n.position
		_parent.add_child(model)
		_models[n.id] = model

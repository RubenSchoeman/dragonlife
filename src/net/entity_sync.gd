class_name EntitySync
extends Node
## Tells each client about the food items (and corpses) near its dragon,
## and the state of the castles near it (garrison counts): per player an
## Interest decides which items enter and leave, and only items and castles
## that changed are sent again. Lives at /root/Main/Session/Entities
## on every machine (its RPCs need the same path). See docs/design/fauna.md.

## Physics ticks between updates to each client (10 per second).
const SEND_EVERY := 6
const ITEM_ENTER := 400.0
const ITEM_LEAVE := 450.0
## Castle state goes to players within this distance (m) of a castle, once a second.
const CASTLE_RANGE := 1500.0
const CASTLE_EVERY := 60

var session: Session
## Server: peer id -> Interest for items.
var _item_interest := {}
## Server: peer id -> {item id -> version the client has}.
var _item_sent := {}
## Server: peer id -> {castle id -> garrison version the client has}.
var _castle_sent := {}
## Server: castles within this distance (m) of a player are sent (tests widen it).
var castle_range := CASTLE_RANGE
## Client: castle id -> {"garrison": {role: count}, "version": int} of the
## castles the server told about (a castle missing here is full).
var castles := {}


func _init(p_session: Session = null) -> void:
	session = p_session


## Server, every physics tick (after the dragons moved).
func server_tick(tick: int) -> void:
	if tick % SEND_EVERY != 0 or session.config.mode == NetConfig.Mode.SINGLEPLAYER:
		return
	var items: Dictionary = session.world.items.items
	var positions := {}
	for id: int in items:
		positions[id] = (items[id] as FoodItem).position
	for player: NetPlayer in session.players.values():
		if player.dragon.simulated:
			continue  # this machine's own player reads the records directly
		_sync_items(player, items, positions)
	if tick % CASTLE_EVERY == 0:
		for player: NetPlayer in session.players.values():
			if not player.dragon.simulated:
				_sync_castles(player)


func _sync_castles(player: NetPlayer) -> void:
	var g := session.fauna.garrisons
	if g == null:
		return
	var peer := player.peer_id
	if not _castle_sent.has(peer):
		_castle_sent[peer] = {}
	var sent: Dictionary = _castle_sent[peer]
	var at := player.dragon.global_position
	var records := []
	for id: StringName in g.garrisons:
		var garrison: CastleGarrison = g.garrisons[id]
		if sent.get(id, -1) == garrison.version:
			continue
		var site := g.find(id)
		if site == null or CastleSites.flat(site.centre, at) > castle_range:
			continue
		sent[id] = garrison.version
		records.append([String(id), garrison.to_save()["garrison"], garrison.version])
	if not records.is_empty():
		castle_sync.rpc_id(peer, records)


func _sync_items(player: NetPlayer, items: Dictionary, positions: Dictionary) -> void:
	var peer := player.peer_id
	if not _item_interest.has(peer):
		var interest := Interest.new()
		interest.enter_range = ITEM_ENTER
		interest.leave_range = ITEM_LEAVE
		_item_interest[peer] = interest
		_item_sent[peer] = {}
	var interest: Interest = _item_interest[peer]
	var sent: Dictionary = _item_sent[peer]
	var change := interest.update(player.dragon.global_position, positions)
	var gone := PackedInt32Array()
	for id: int in change["leave"]:
		gone.append(id)
		sent.erase(id)
	var records := []
	for id: int in interest.visible:
		var item: FoodItem = items[id]
		if sent.get(id, -1) != item.version:
			sent[id] = item.version
			records.append(item.to_record())
	if not records.is_empty() or not gone.is_empty():
		item_sync.rpc_id(peer, records, gone)


## Server: forget a player who left.
func forget_peer(peer: int) -> void:
	_item_interest.erase(peer)
	_item_sent.erase(peer)
	_castle_sent.erase(peer)


## Server: how many items a client has been told about (tests, `net`).
func items_seen_by(peer: int) -> int:
	var interest: Interest = _item_interest.get(peer)
	return 0 if interest == null else interest.visible.size()


## Client: items that entered or changed (full records), and ones gone.
@rpc("authority", "call_remote", "reliable")
func item_sync(records: Array, gone: PackedInt32Array) -> void:
	var world := session.world
	if world == null:
		return
	for id in gone:
		world.items.remove(id)
	for r: Variant in records:
		var item := FoodItem.from_record(r) if r is Array else null
		if item != null:
			world.items.put(item)


## Client: castles whose state changed: [id, {role: count}, version].
@rpc("authority", "call_remote", "reliable")
func castle_sync(records: Array) -> void:
	for r: Variant in records:
		if r is Array and (r as Array).size() == 3 and r[1] is Dictionary:
			castles[StringName(str(r[0]))] = {"garrison": r[1], "version": int(r[2])}

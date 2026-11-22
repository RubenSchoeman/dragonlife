class_name EntitySync
extends Node
## Tells each client about the food items (and corpses) near its dragon,
## and the state of the castles and farms near it (garrison counts, wall
## damage, pen counts and produce): per player an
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
## Server: peer id -> {castle id -> [garrison version, walls version,
## economy version] the client has}.
var _castle_sent := {}
## Server: peer id -> {farm id -> herds + work version the client has}.
var _farm_sent := {}
## Client: farm id -> {"pens": {kind: heads left}, "produce": {kind: [stock,
## at]}, "plots": [PlotState record, ...], "farmers": n, "store": {good: units},
## "version": int} of the farms the server told about (a farm missing here
## is untouched: full pens, full produce, fields worked out from the seed).
var farms := {}
## Server: castles within this distance (m) of a player are sent (tests widen it).
var castle_range := CASTLE_RANGE
## Client: castle id -> {"garrison": {role: count}, "version": int,
## "walls": {segment index: damage}, "walls_version": int, "econ": {"store",
## "coin", "fed", "want"} (GarrisonService.econ_record), "econ_version": int}
## of the castles the server told about (a castle missing here is full and
## whole; one with no "garrison" has its full garrison; one with no "econ"
## has not been told about yet).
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
		if player.body.simulated:
			continue  # this machine's own player reads the records directly
		_sync_items(player, items, positions)
	if tick % CASTLE_EVERY == 0:
		for player: NetPlayer in session.players.values():
			if not player.body.simulated:
				_sync_castles(player)
				_sync_farms(player)


func _sync_castles(player: NetPlayer) -> void:
	var g := session.fauna.garrisons
	var w := session.castle_walls
	var peer := player.peer_id
	if not _castle_sent.has(peer):
		_castle_sent[peer] = {}
	var sent: Dictionary = _castle_sent[peer]
	var at := player.body.global_position
	var ids := {}
	if g != null:
		ids.merge(g.garrisons)
	if w != null:
		ids.merge(w.walls)
	var records := []
	for id: StringName in ids:
		var garrison: CastleGarrison = g.garrisons.get(id) if g != null else null
		var walls: CastleWalls = w.walls.get(id) if w != null else null
		var econ := g != null and garrison != null
		var versions := [garrison.version if garrison != null else -1, walls.version if walls != null else -1,
				g.econ_version(id) if econ else -1]
		if sent.get(id, []) == versions:
			continue
		var site := g.find(id) if g != null else session.world.castle_sites().by_id(id)
		if site == null or CastleSites.flat(site.centre, at) > castle_range:
			continue
		sent[id] = versions
		records.append(castle_record(id, garrison, walls, g.econ_record(id) if econ else {}, versions[2]))
	if not records.is_empty():
		castle_sync.rpc_id(peer, records)


## Farm states (pen counts, produce; plots, farmers, barn) of the farms
## within castle range that changed since this player was last told
## (docs/design/farms.md, "Phase 25" and "Phase 26").
func _sync_farms(player: NetPlayer) -> void:
	var fa := session.fauna.farm_animals
	var fw := session.fauna.farm_work
	if fa == null:
		return
	var peer := player.peer_id
	if not _farm_sent.has(peer):
		_farm_sent[peer] = {}
	var sent: Dictionary = _farm_sent[peer]
	var at := player.body.global_position
	var ids := {}
	for id: StringName in fa.herds:
		ids[id] = true
	if fw != null:
		for id: StringName in fw.works:
			ids[id] = true
	var fb := session.farm_buildings
	for id: StringName in fb.walls:
		ids[id] = true
	var records := []
	for id: StringName in ids:
		var h: FarmHerds = fa.herds.get(id)
		var w: FarmWork = fw.works.get(id) if fw != null else null
		var walls: CastleWalls = fb.walls.get(id)
		var version := (h.version if h != null else 0) + (w.version if w != null else 0) + (walls.version if walls != null else 0)
		if int(sent.get(id, -1)) == version:
			continue
		var site := fa.find(id)
		if site == null:
			site = fb.by_id(id)
		if site == null or CastleSites.flat(site.centre, at) > castle_range:
			continue
		sent[id] = version
		records.append(farm_record(id, h, w, walls))
	if not records.is_empty():
		farm_sync.rpc_id(peer, records)


## One farm's state for a client: [id, {"pens", "produce", "plots",
## "farmers", "store", "coin", "walls"}, version] (any part may be missing).
static func farm_record(id: StringName, h: FarmHerds, w: FarmWork = null, walls: CastleWalls = null) -> Array:
	var rec := h.to_save() if h != null else {}
	if w != null:
		rec.merge(w.to_save(), true)
		rec["coin"] = w.store.coin  # always: a purse back at its start must reach the client too
	if walls != null:
		rec["walls"] = walls.to_save()
	return [String(id), rec, (h.version if h != null else 0) + (w.version if w != null else 0) + (walls.version if walls != null else 0)]


## Client: farms whose state changed (records from farm_record()).
@rpc("authority", "call_remote", "reliable")
func farm_sync(records: Array) -> void:
	for r: Variant in records:
		if r is Array and (r as Array).size() == 3 and r[1] is Dictionary:
			var rec: Dictionary = (r[1] as Dictionary).duplicate()
			rec["version"] = int(r[2])
			var id := StringName(str(r[0]))
			farms[id] = rec
			# Broken buildings turn to heaps here too.
			var fb := session.farm_buildings if session != null else null
			var site := fb.by_id(id) if fb != null else null
			if site != null and (rec.has("walls") or fb.walls.has(id)):
				fb.set_damage(site, CastleWalls.damage_from(rec.get("walls", {})))


## One castle's state for a client: [id, {role: count} or null, garrison
## version (-1: none), {segment index: damage}, walls version (-1: none),
## economy record (GarrisonService.econ_record), economy version (-1: none)].
static func castle_record(id: StringName, garrison: CastleGarrison, walls: CastleWalls,
		econ: Dictionary = {}, econ_version: int = -1) -> Array:
	return [String(id),
			garrison.to_save()["garrison"] if garrison != null else null,
			garrison.version if garrison != null else -1,
			walls.to_save() if walls != null else {},
			walls.version if walls != null else -1,
			econ, econ_version]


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
	var change := interest.update(player.body.global_position, positions)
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
	_farm_sent.erase(peer)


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


## Client: castles whose state changed (records from castle_record()). A
## change to the walls turns the broken segments to rubble here too.
@rpc("authority", "call_remote", "reliable")
func castle_sync(records: Array) -> void:
	for r: Variant in records:
		if r is Array and (r as Array).size() == 7:
			apply_castle_record(r)


## Client: takes one castle record.
func apply_castle_record(r: Array) -> void:
	var id := StringName(str(r[0]))
	var rec: Dictionary = castles.get(id, {})
	if r[1] is Dictionary:
		rec["garrison"] = r[1]
		rec["version"] = int(r[2])
	var walls_version := int(r[4])
	if walls_version >= 0 and walls_version != int(rec.get("walls_version", -1)):
		rec["walls"] = r[3] if r[3] is Dictionary else {}
		rec["walls_version"] = walls_version
		var site := session.world.castle_sites().by_id(id) if session != null and session.world != null else null
		if site != null and session.castle_walls != null:
			session.castle_walls.set_damage(site, CastleWalls.damage_from(rec["walls"]), walls_version)
	if int(r[6]) >= 0 and r[5] is Dictionary:
		rec["econ"] = r[5]
		rec["econ_version"] = int(r[6])
	castles[id] = rec

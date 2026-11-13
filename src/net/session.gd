class_name Session
extends Node
## One game session: singleplayer, host, client or dedicated server (see
## NetConfig). Starts the network peer, runs the join handshake, keeps the
## player list (server) and creates the world and the dragons. All game RPCs
## live here, at /root/Main/Session on every machine.
## See docs/design/networking.md.

signal world_ready(world: World)
## The local player's own dragon exists (not on a dedicated server).
signal local_dragon_ready(dragon: Dragon)
## The game cannot go on (connection lost or refused).
signal ended(reason: String)

const PROTOCOL_VERSION := 1
const MAX_CLIENTS := 16
## Players after the first spawn round a circle this wide (m).
const SPAWN_RING := 20.0
## Server-side terrain around each remote player: enough for collision.
const PROXY_VIEW_DISTANCE := 300
## Seconds a refused client gets to read the reason before it is cut off.
const REFUSE_GRACE := 0.5

var config: NetConfig
var world: World
## Dragons are added under this node (Main).
var dragon_parent: Node
## Physics ticks since this session started (60 per second).
var tick := 0
## This machine's own dragon (null on a dedicated server or before welcome).
var local_dragon: Dragon
## net id -> Dragon, every dragon this machine knows about.
var dragons := {}
## Server only: peer id -> NetPlayer.
var players := {}

## Client: number of the last correction the server sent us.
var _correction_seq := 0
var _next_id := 1
var _players_joined := 0
var _land_spawn := Vector2.INF


func _init(p_config: NetConfig = null) -> void:
	config = p_config if p_config != null else NetConfig.new()


## Starts the chosen mode. Singleplayer, host and dedicated have their world
## (and local dragon) when this returns; a client gets them after `welcome`.
func start() -> Error:
	match config.mode:
		NetConfig.Mode.SINGLEPLAYER:
			multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		NetConfig.Mode.HOST, NetConfig.Mode.DEDICATED:
			var peer := ENetMultiplayerPeer.new()
			var err := peer.create_server(config.port, MAX_CLIENTS)
			if err != OK:
				push_error("Could not open port %d (error %d)" % [config.port, err])
				return err
			multiplayer.multiplayer_peer = peer
			multiplayer.peer_disconnected.connect(_on_peer_disconnected)
			print("[net] %s on port %d, seed %d" % [config.mode_name(), config.port, config.world_seed])
		NetConfig.Mode.CLIENT:
			var peer := ENetMultiplayerPeer.new()
			var err := peer.create_client(config.address, config.port)
			if err != OK:
				push_error("Could not connect to %s:%d (error %d)" % [config.address, config.port, err])
				return err
			multiplayer.multiplayer_peer = peer
			multiplayer.connected_to_server.connect(_on_connected)
			multiplayer.connection_failed.connect(func() -> void: ended.emit("Could not connect to %s:%d" % [config.address, config.port]))
			multiplayer.server_disconnected.connect(func() -> void: ended.emit("The server closed the connection"))
			print("[net] connecting to %s:%d" % [config.address, config.port])
			return OK
	if config.mode == NetConfig.Mode.DEDICATED:
		# Nothing to draw: do not spin a CPU core.
		Engine.max_fps = 60
	_create_world(config.world_seed)
	if config.has_local_player():
		var player := _add_player(multiplayer.get_unique_id(), config.player_name, DragonDef.load_by_id(config.dragon_type))
		local_dragon = player.dragon
		local_dragon_ready.emit(local_dragon)
	return OK


func is_server() -> bool:
	return config.is_server()


## Moves the local player's dragon (debug `tp`). The server decides where
## dragons are, so a client asks it.
func teleport_local(pos: Vector3) -> void:
	if local_dragon == null:
		return
	if is_server():
		local_dragon.teleport(pos)
	else:
		request_teleport.rpc_id(1, pos)


## Moves a player's dragon (server).
func teleport_player(peer: int, pos: Vector3) -> void:
	var player: NetPlayer = players.get(peer)
	if player == null:
		return
	if player.dragon.simulated:
		player.dragon.teleport(pos)
	else:
		var s := player.last_state.duplicate_state()
		s.position = pos
		s.velocity = Vector3.ZERO
		s.mode = DragonMode.AIR
		_correct(player, s)


## Text for the `net` debug command.
func describe() -> String:
	var lines := PackedStringArray()
	lines.append("%s, peer %d, tick %d, %d dragons" % [config.mode_name(), multiplayer.get_unique_id(), tick, dragons.size()])
	for peer: int in players:
		var p: NetPlayer = players[peer]
		var pos := p.dragon.global_position
		lines.append("  peer %d %s: dragon %d at %.0f %.0f %.0f, %d reports, %d rejected" % [
				peer, p.player_name, p.dragon.net_id, pos.x, pos.y, pos.z, p.reports, p.rejected_moves])
	return "\n".join(lines)


func _exit_tree() -> void:
	if multiplayer.multiplayer_peer != null and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


func _physics_process(_delta: float) -> void:
	tick += 1


# --- Shared -----------------------------------------------------------------

func _create_world(world_seed: int) -> void:
	world = World.new(world_seed)
	world.name = "World"
	dragon_parent.add_child(world)
	world_ready.emit(world)


## Creates a dragon node. `simulated`: moved by its own rules here (the local
## player's own dragon) rather than by network states (a puppet).
func _make_dragon(id: int, def: DragonDef, owner: int, p_name: String, simulated: bool) -> Dragon:
	var d := Dragon.new(def, world)
	d.name = "Dragon%d" % id
	d.net_id = id
	d.owner_peer = owner
	d.player_name = p_name
	d.simulated = simulated
	if not simulated:
		d.net_buffer = StateBuffer.new(Engine.physics_ticks_per_second)
	dragon_parent.add_child(d)
	dragons[id] = d
	return d


func _remove_dragon(id: int) -> void:
	var d: Dragon = dragons.get(id)
	if d == null:
		return
	dragons.erase(id)
	d.queue_free()


# --- Server -----------------------------------------------------------------

## Creates a player and its dragon at a spawn point (server).
func _add_player(peer: int, p_name: String, def: DragonDef) -> NetPlayer:
	var id := _next_id
	_next_id += 1
	var local := peer == multiplayer.get_unique_id()
	var d := _make_dragon(id, def, peer, p_name, local)
	var spawn := _spawn_point(_players_joined)
	_players_joined += 1
	d.teleport(spawn, PI * 0.75)
	if not local:
		# The server needs loaded terrain (with collision) round every player.
		var viewer := world.add_viewer(d, true)
		viewer.view_distance = PROXY_VIEW_DISTANCE
		viewer.requires_visuals = false
	var player := NetPlayer.new(peer, p_name, d)
	player.last_state = DragonState.capture(d, id)
	player.last_server_tick = tick
	players[peer] = player
	print("[net] %s joined (peer %d, dragon %d)" % [p_name, peer, id])
	return player


## Where the n-th player to join appears: on land near the world centre,
## later players spread round a circle.
func _spawn_point(n: int) -> Vector3:
	if _land_spawn == Vector2.INF:
		_land_spawn = world.shape.find_land(Vector2.ZERO)
	var p := _land_spawn
	if n > 0:
		var angle := float(n) * 2.4
		p += Vector2(cos(angle), sin(angle)) * SPAWN_RING
	return Vector3(p.x, maxf(world.shape.height_at(p.x, p.y), TerrainShape.SEA_LEVEL) + 1.0, p.y)


func _on_peer_disconnected(peer: int) -> void:
	var player: NetPlayer = players.get(peer)
	if player == null:
		return
	players.erase(peer)
	print("[net] %s left (peer %d)" % [player.player_name, peer])
	_remove_dragon(player.dragon.net_id)


## Puts a remote player's dragon somewhere else: the server copy at once,
## the client when the correction arrives.
func _correct(player: NetPlayer, state: DragonState) -> void:
	player.correction_seq += 1
	player.last_state = state
	player.last_client_tick = -1
	player.last_server_tick = tick
	var d := player.dragon
	d.net_buffer.clear()
	d.net_buffer.push(float(tick), state)
	state.apply_to_puppet(d, 0.0)
	d.reset_physics_interpolation()
	correct.rpc_id(player.peer_id, player.correction_seq, state.pack())


@rpc("any_peer", "call_remote", "reliable")
func request_teleport(pos: Vector3) -> void:
	# Debug only, no permission check yet (see docs/design/networking.md).
	if is_server():
		teleport_player(multiplayer.get_remote_sender_id(), pos)


func _refuse(peer: int, reason: String) -> void:
	print("[net] refused peer %d: %s" % [peer, reason])
	refused.rpc_id(peer, reason)
	get_tree().create_timer(REFUSE_GRACE).timeout.connect(func() -> void:
		if multiplayer.multiplayer_peer != null and peer in multiplayer.get_peers():
			multiplayer.multiplayer_peer.disconnect_peer(peer))


@rpc("any_peer", "call_remote", "reliable")
func hello(version: int, p_name: String, dragon_type: String) -> void:
	if not is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	if players.has(peer):
		return
	if version != PROTOCOL_VERSION:
		_refuse(peer, "Different game version (server %d, you %d)" % [PROTOCOL_VERSION, version])
		return
	if not DragonDef.exists(StringName(dragon_type)):
		_refuse(peer, "Unknown dragon type: %s" % dragon_type)
		return
	var player := _add_player(peer, p_name.left(32), DragonDef.load_by_id(StringName(dragon_type)))
	var d := player.dragon
	welcome.rpc_id(peer, world.world_seed, tick, world.clock.seconds, d.net_id, d.global_position, d.motion.yaw)


# --- Client -----------------------------------------------------------------

func _on_connected() -> void:
	print("[net] connected as peer %d" % multiplayer.get_unique_id())
	hello.rpc_id(1, PROTOCOL_VERSION, config.player_name, String(config.dragon_type))


@rpc("authority", "call_remote", "reliable")
func welcome(world_seed: int, _server_tick: int, world_seconds: float, dragon_id: int, pos: Vector3, yaw: float) -> void:
	if world != null:
		return
	print("[net] welcome: seed %d, dragon %d" % [world_seed, dragon_id])
	_create_world(world_seed)
	world.clock.seconds = world_seconds
	local_dragon = _make_dragon(dragon_id, DragonDef.load_by_id(config.dragon_type), multiplayer.get_unique_id(), config.player_name, true)
	local_dragon.teleport(pos, yaw)
	local_dragon_ready.emit(local_dragon)


@rpc("authority", "call_remote", "reliable")
func refused(reason: String) -> void:
	ended.emit("The server refused to let you in: %s" % reason)


@rpc("authority", "call_remote", "reliable")
func correct(seq: int, bytes: PackedByteArray) -> void:
	var s := DragonState.unpack(bytes)
	if local_dragon == null or s == null:
		return
	_correction_seq = seq
	local_dragon.teleport(s.position, s.yaw)
	local_dragon.motion.mode = s.mode
	local_dragon.motion.velocity = s.velocity

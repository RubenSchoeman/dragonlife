class_name Session
extends Node
## One game session: singleplayer, host, client or dedicated server (see
## NetConfig). Starts the network peer, runs the join handshake, keeps the
## player list (server) and creates the world and the dragons. All game RPCs
## live here, at /root/Main/Session on every machine.
## See docs/design/networking.md.

signal world_ready(world: World)
## The local player's own body exists (not on a dedicated server).
signal local_body_ready(body: PlayerBody)
## The game cannot go on (connection lost or refused).
signal ended(reason: String)
## Server: the world was written to its save (`auto` for an autosave).
signal saved(message: String, auto: bool)

const PROTOCOL_VERSION := 44
const MAX_CLIENTS := 16
## Players after the first spawn round a circle this wide (m).
const SPAWN_RING := 20.0
## Seconds a refused client gets to read the reason before it is cut off.
const REFUSE_GRACE := 0.5
## Physics ticks between snapshots (60 / 3 = 20 per second).
const SNAPSHOT_EVERY := 3
## How far in the past (ticks) puppets are shown, so there is a newer state
## to interpolate toward: clients get 20 snapshots/s, the server 60 reports/s.
const CLIENT_DELAY_TICKS := 6.0
const SERVER_DELAY_TICKS := 3.0
## Physics ticks between world clock updates to clients (10 s).
const TIME_SYNC_EVERY := 600
const CHANNEL_SNAPSHOT := 1
const CHANNEL_REPORT := 2
## Ops per edit_log message (14 bytes each).
const EDIT_LOG_CHUNK := 1000
## Physics ticks between autosaves (1 minute; a save is small and quick).
const AUTOSAVE_EVERY := 3600
## Physics ticks between vitals updates to each owner (10 per second).
const VITALS_EVERY := 6
const CHANNEL_VITALS := 3
## Seconds a dead dragon lies there before its next life starts.
const RESPAWN_SECONDS := 5.0
## A human player starts at the gate of a held castle within this (m) of
## where it died or of the world spawn; else at the world spawn.
const HUMAN_CASTLE_RANGE := 3000.0
## How far outside the gate's ramp a human player appears (m).
const HUMAN_GATE_OUT := 6.0
## Ticks after which a player's XP is sent again even if unchanged.
const XP_RESEND_TICKS := 300

## Seconds a client waits for the server to answer before it gives up
## (scenarios shorten it).
static var connect_timeout := 10.0

var config: NetConfig
## Why `start()` failed, for the menu ("" when it did not).
var start_error := ""
## Set once `ended` was sent (a refusal is followed by the disconnect).
var has_ended := false
var world: World
## Dragons are added under this node (Main).
var dragon_parent: Node
## Physics ticks since this session started (60 per second).
var tick := 0
## This machine's own player body (null on a dedicated server or before
## welcome). docs/design/human_player.md.
var local_body: PlayerBody
## The local body if it is a dragon, else null.
var local_dragon: Dragon:
	get:
		return local_body as Dragon
## net id -> PlayerBody, every networked body this machine knows about.
var bodies := {}
## net id -> Dragon: the dragons among `bodies` (NPC dragons, dragon players).
var dragons := {}
## Server only: peer id -> NetPlayer.
var players := {}
## Difficulty ratios (dig_power too) and creative mode. The server's are
## the real ones (saved with the world); clients get a copy.
var settings := WorldSettings.new()
## Server: the save this world is written to (null = not saving).
var world_save: WorldSave
## Server: physics ticks between autosaves (0 = off).
var autosave_every := AUTOSAVE_EVERY
## Server: `Time.get_ticks_msec()` of the last save that succeeded (-1 = none).
var last_saved_msec := -1
## The tick of the last save, so leaving right after one does not repeat it.
var _saved_tick := -1
## Server: where players were when last seen (name -> save record).
var _saved_players := {}
## Food items, corpses and creatures sent to clients by range (all machines).
var entities: EntitySync
## Client: farm id -> FarmWork drawn from (farm_fields).
var _client_fields := {}
## Animals: the server runs them, everyone draws the ones near them.
var fauna: FaunaService
## Bites, claws, gripping and carrying.
var combat: CombatService
## Every machine: shows melee impacts (lunge, hit-stop, flinch, shake).
var impacts: ImpactFx
## A human player's weapons (Phase 22 Part C).
var weapons: WeaponService
## Human players on horses (Phase 22 Part D).
var rides: RideService
## Server: damage to castle walls (docs/design/castles.md, Phase 20).
var castle_walls: CastleWallService
## Farm buildings' damage (server; clients by the farm record).
var farm_buildings: FarmBuildingService
## Abilities (breath, projectiles).
var abilities: AbilityService
## Wildfire: burning ground and plants (docs/design/abilities.md, "Wildfire").
var fires: FireService
## Ground patches abilities leave (frost, ice, …; docs/design/kin.md, "Part b").
var patches: PatchService
## The storm and its lightning (docs/design/storms.md).
var storms: StormService
## Server: edible plants near a mouth, and how much is left on eaten ones.
var plants: FloraFinder
var harvest := PlantHarvest.new()
## Server: dry grass and sticks knocked off plants (claw strikes).
var gathered := ThingHarvest.new()
## Server: the mothers at the nests (NPC dragons).
var mothers: MotherService
## Server: the players' mates at their built nests (NPC dragons).
var mates: MateService
## Server: eggs and young of the players' built nests (NPC dragons).
var brood: BroodService
## Server: the wild dragons in their territories (NPC dragons).
var wild: WildDragonService
## Server: players courting wild dragons (docs/design/nesting.md).
var courtship: CourtshipService
## The nests players built (docs/design/nesting.md).
var nesting: NestService
## Server: raid timers of the nests near castles (docs/design/raids.md).
var raids: RaidService
## The hunt sense (Phase 14).
var hunting: HuntService
## The local dragon's target (R), this machine only.
var targeting: Targeting
## Emotes (the radial menu on R): the server checks them; every machine knows its player's family.
var emotes: EmoteService
## The smell of other dragons: the server tells each player, the HUD's compass shows it.
var scents: ScentService
## Orders to the players' families and the hurt log (server; OrderService).
var orders: OrderService
## Server: every dragon nobody plays, net id -> NpcDragon.
var npcs := {}
## The time menu (pause, fast forward); singleplayer only.
var time_control := TimeControl.new()
## Plays the sound cues on this machine (docs/design/polish.md).
var cues: SoundCues
## Server: how often each target's hit and cry may be cued.
var cue_gate := SoundCueRules.new()

## Client: number of the last correction the server sent us.
var _correction_seq := 0
## Client: maps server ticks to ours.
var _server_clock := RemoteClock.new()
var _next_id := 1
var _next_item_id := 1
var _players_joined := 0
var _land_spawn := Vector2.INF
## Tick when the local dragon may take its next bite.
var _next_local_dig := 0


func _init(p_config: NetConfig = null) -> void:
	config = p_config if p_config != null else NetConfig.new()
	# Run after the dragons have moved this tick, so reports and snapshots
	# carry this tick's positions.
	process_physics_priority = 10
	entities = EntitySync.new(self)
	entities.name = "Entities"
	add_child(entities)
	fauna = FaunaService.new(self)
	fauna.name = "Fauna"
	add_child(fauna)
	combat = CombatService.new(self)
	castle_walls = CastleWallService.new(self)
	farm_buildings = FarmBuildingService.new(self)
	combat.name = "Combat"
	add_child(combat)
	impacts = ImpactFx.new(self)
	impacts.name = "Impacts"
	add_child(impacts)
	abilities = AbilityService.new(self)
	abilities.name = "Abilities"
	add_child(abilities)
	fires = FireService.new(self)
	fires.name = "Fires"
	add_child(fires)
	patches = PatchService.new(self)
	patches.name = "Patches"
	add_child(patches)
	storms = StormService.new(self)
	storms.name = "Storms"
	add_child(storms)
	weapons = WeaponService.new(self)
	weapons.name = "Weapons"
	add_child(weapons)
	rides = RideService.new(self)
	rides.name = "Rides"
	add_child(rides)
	hunting = HuntService.new(self)
	hunting.name = "Hunting"
	add_child(hunting)
	targeting = Targeting.new(self)
	targeting.name = "Targeting"
	add_child(targeting)
	nesting = NestService.new(self)
	nesting.name = "Nesting"
	add_child(nesting)
	mothers = MotherService.new(self)
	mates = MateService.new(self)
	brood = BroodService.new(self)
	wild = WildDragonService.new(self)
	courtship = CourtshipService.new(self)
	emotes = EmoteService.new(self)
	scents = ScentService.new(self)
	orders = OrderService.new(self)
	raids = RaidService.new(self)
	cues = SoundCues.new()
	cues.name = "Cues"
	add_child(cues)


## Starts the chosen mode. Singleplayer, host and dedicated have their world
## (and local dragon) when this returns; a client gets them after `welcome`.
func start() -> Error:
	if config.is_server() and not config.save_name.is_empty():
		var err := _open_save()
		if err != OK:
			if start_error.is_empty():
				start_error = "Could not open the save %s" % config.save_name
			return err
	match config.mode:
		NetConfig.Mode.SINGLEPLAYER:
			multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		NetConfig.Mode.HOST, NetConfig.Mode.DEDICATED:
			var peer := ENetMultiplayerPeer.new()
			var err := peer.create_server(config.port, MAX_CLIENTS)
			if err != OK:
				start_error = "Could not open port %d (in use by another game?)" % config.port
				push_error("%s (error %d)" % [start_error, err])
				return err
			multiplayer.multiplayer_peer = peer
			multiplayer.peer_disconnected.connect(_on_peer_disconnected)
			print("[net] %s on port %d, seed %d" % [config.mode_name(), config.port, config.world_seed])
		NetConfig.Mode.CLIENT:
			var peer := ENetMultiplayerPeer.new()
			var err := peer.create_client(config.address, config.port)
			if err != OK:
				start_error = "Could not connect to %s:%d" % [config.address, config.port]
				push_error("%s (error %d)" % [start_error, err])
				return err
			multiplayer.multiplayer_peer = peer
			multiplayer.connected_to_server.connect(_on_connected)
			multiplayer.connection_failed.connect(_on_connection_failed)
			multiplayer.server_disconnected.connect(_on_server_disconnected)
			get_tree().create_timer(connect_timeout, true, false, true).timeout.connect(_on_connect_timeout)
			print("[net] connecting to %s:%d" % [config.address, config.port])
			return OK
	if config.mode == NetConfig.Mode.DEDICATED:
		# Nothing to draw: do not spin a CPU core.
		Engine.max_fps = 60
		if not Cmdline.user_args().has("scenario"):
			var console := ServerConsole.new()
			console.name = "ServerConsole"
			add_child(console)
			print("[net] type a command and Enter (help, net, players, save, quit). Stop with 'quit' to save.")
	if world_save == null:
		settings.from_dict(config.world_settings)
	_create_world(config.world_seed)
	_apply_save()
	if config.has_local_player():
		var player := _add_player(multiplayer.get_unique_id(), config.player_name, DragonDef.load_by_id(config.dragon_type), config.body_kind)
		_set_local_body(player.body)
	return OK


func is_server() -> bool:
	return config.is_server()


## Whether this game may be paused and sped up (singleplayer only).
## Sleepers wake when they let go or die, and the clock runs ×8 while every
## player sleeps (server; SleepTime, docs/design/gecko_climb.md).
func _sleep_tick() -> void:
	var sleeping := 0
	for player: NetPlayer in players.values():
		var d := player.dragon
		if d == null:
			continue
		if d.vitals.asleep and DragonSleep.wakes(d.motion.mode, d.vitals.dead):
			d.vitals.asleep = false
		if d.vitals.asleep:
			sleeping += 1
	if world == null:
		return
	var menu := time_control.speed if can_control_time() else 1.0
	var speed := SleepTime.speed(sleeping, players.size(), menu)
	if not is_equal_approx(speed, world.clock.speed):
		world.clock.speed = speed
		if config.mode != NetConfig.Mode.SINGLEPLAYER:
			sync_time.rpc(world.clock.seconds, world.clock.rate(), world.weather.to_dict(), world.storm.to_dict())


## Players asleep, and players (for the HUD's "1 of 3").
func sleepers() -> Vector2i:
	var n := 0
	for player: NetPlayer in players.values():
		if player.dragon != null and player.dragon.is_asleep():
			n += 1
	return Vector2i(n, players.size())


func can_control_time() -> bool:
	return TimeControl.allowed(config.mode)


## Puts `time_control` into effect: pausing stops the whole game (the time
## menu, HUD and console keep running), the speed runs in-game time faster.
## Does nothing in a shared game. Returns what it did, for the console.
func apply_time_control() -> String:
	if not can_control_time():
		time_control = TimeControl.new()
		return "Time can only be paused or sped up in singleplayer"
	if world != null:
		world.clock.speed = time_control.speed
	get_tree().paused = time_control.paused
	return "Time: %s" % time_control.label()


## Moves the local player's body (debug `tp`). The server decides where
## bodies are, so a client asks it.
func teleport_local(pos: Vector3) -> void:
	if local_body == null:
		return
	if is_server():
		local_body.teleport(pos)
	else:
		request_teleport.rpc_id(1, pos)


## Moves a player's body (server).
func teleport_player(peer: int, pos: Vector3) -> void:
	var player: NetPlayer = players.get(peer)
	if player == null:
		return
	if player.body.simulated:
		player.body.teleport(pos)
	else:
		var s := player.last_state.duplicate_state()
		s.position = pos
		s.velocity = Vector3.ZERO
		s.dead = player.body.vitals.dead
		_correct(player, s)
	player.fall.clear()


## Changes the world settings (server): kept for the save and sent to
## every client. Turning creative mode on fills every player's vitals.
func apply_settings(new_settings: WorldSettings) -> void:
	var was_creative := settings.creative
	settings = new_settings.copy()
	if settings.creative and not was_creative:
		for player: NetPlayer in players.values():
			if not player.body.vitals.dead:
				player.body.vitals.reset()
	if config.mode != NetConfig.Mode.SINGLEPLAYER:
		world_settings.rpc(settings.to_dict())


@rpc("authority", "call_remote", "reliable")
func world_settings(d: Dictionary) -> void:
	settings.from_dict(d)


## Text for the `net` debug command.
func describe() -> String:
	var lines := PackedStringArray()
	lines.append("%s, peer %d, tick %d, %d dragons" % [config.mode_name(), multiplayer.get_unique_id(), tick, dragons.size()])
	for peer: int in players:
		var p: NetPlayer = players[peer]
		var pos := p.body.global_position
		lines.append("  peer %d %s: %s %d at %.0f %.0f %.0f, %d reports, %d rejected %s, %d bites, %d refused %s" % [
				peer, p.player_name, p.body.body_kind(), p.body.net_id, pos.x, pos.y, pos.z, p.reports, p.rejected_moves, p.last_rejection,
				p.digs, p.refused_digs, p.last_dig_refusal])
		lines.append("    %s; last ate %s" % [p.body.vitals.describe(), p.last_feed if not p.last_feed.is_empty() else "nothing yet"])
	return "\n".join(lines)


func _exit_tree() -> void:
	if is_server() and world_save != null and world != null and _saved_tick != tick:
		save_world()
	if multiplayer.connected_to_server.is_connected(_on_connected):
		multiplayer.connected_to_server.disconnect(_on_connected)
		multiplayer.connection_failed.disconnect(_on_connection_failed)
		multiplayer.server_disconnected.disconnect(_on_server_disconnected)
	if multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.disconnect(_on_peer_disconnected)
	if multiplayer.multiplayer_peer != null and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


func _physics_process(_delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	tick += 1
	if world != null:
		world.storm.wind_ratio = settings.storm_wind
	_update_puppets()
	_update_local_dig()
	var t := Time.get_ticks_usec()
	PerfStats.add(&"puppets", t - t0)
	if world != null:
		combat.tick()
		t = _lap(&"combat", t)
		abilities.tick()
		fires.tick()
		patches.tick()
		weapons.tick()
		rides.tick()
		t = _lap(&"abilities", t)
	if is_server():
		_update_vitals()
		if world_save != null and autosave_every > 0 and tick % autosave_every == 0:
			save_world(true)
		t = _lap(&"vitals", t)
		_update_npcs()
		t = _lap(&"npcs", t)
		if tick % TIME_SYNC_EVERY == 0:
			cue_gate.prune(server_seconds())
		mothers.server_tick(tick)
		t = _lap(&"mothers", t)
		mates.server_tick(tick)
		brood.server_tick(tick)
		t = _lap(&"mates_brood", t)
		emotes.server_tick(tick)
		scents.server_tick(tick)
		orders.server_tick(tick)
		t = _lap(&"courtship", t)
		wild.server_tick(tick)
		t = _lap(&"wild", t)
		if tick % SNAPSHOT_EVERY == 0:
			_send_snapshots()
		t = _lap(&"snapshots", t)
		fauna.server_tick(tick)
		t = _lap(&"fauna", t)
		raids.server_tick(tick)
		storms.server_tick(tick)
		entities.server_tick(tick)
		_sleep_tick()
		if tick % VITALS_EVERY == 0:
			_send_vitals()
		if tick % TIME_SYNC_EVERY == 0 and config.mode != NetConfig.Mode.SINGLEPLAYER:
			sync_time.rpc(world.clock.seconds, world.clock.rate(), world.weather.to_dict(), world.storm.to_dict())
		t = _lap(&"entities", t)
	elif local_body != null and _is_connected():
		_age_local(1.0 / Engine.physics_ticks_per_second)
		report_move.rpc_id(1, tick, _correction_seq, local_body.capture_state(local_body.net_id).pack())
	PerfStats.add(&"session", Time.get_ticks_usec() - t0)


## Adds the time since `since` to `section`; returns now (the next lap's start).
static func _lap(section: StringName, since: int) -> int:
	var now := Time.get_ticks_usec()
	PerfStats.add(section, now - since)
	return now


func _is_connected() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## Shows every puppet at its interpolated state a little in the past.
func _update_puppets() -> void:
	var t := float(tick) - (SERVER_DELAY_TICKS if is_server() else CLIENT_DELAY_TICKS)
	var dt := 1.0 / Engine.physics_ticks_per_second
	for b: PlayerBody in bodies.values():
		if b.simulated or b.net_buffer == null:
			continue
		var s := b.net_buffer.sample(t)
		if s != null:
			b.apply_state(s, dt)
			b.net_buffer.drop_before(t)


## Asks for a bite while the local player holds the dig key, at the
## allowed rate.
func _update_local_dig() -> void:
	if local_dragon == null or not local_dragon.digging:
		return
	if tick < _next_local_dig:
		return
	# Holding the ability key too digs harder with a dig boost (earth).
	var d := local_dragon
	var boost := AbilityRules.dig_boost(d.ability, d.input.ability, d.vitals.energy.value)
	_next_local_dig = tick + DigRules.interval_ticks(d.def, settings.dig_power * boost, Engine.physics_ticks_per_second)
	if is_server():
		try_dig(multiplayer.get_unique_id(), d.input.dig_target, boost > 1.0)
	elif _is_connected():
		request_dig.rpc_id(1, d.input.dig_target, boost > 1.0)


var _remote_status := PlayerStatusPack.new()


## The local player's vitals (the real ones on a server, the copy sent by
## the server on a client); null without a local body.
func local_vitals() -> Vitals:
	return local_body.vitals if local_body != null else null


## Runs every player's vitals for one tick (server).
func _update_vitals() -> void:
	var ratios := settings.effective()
	var dt := 1.0 / Engine.physics_ticks_per_second
	for player: NetPlayer in players.values():
		var d := player.dragon
		if d == null:
			_update_human(player, ratios, dt)
			continue
		if d.vitals.dead:
			_update_dead(player)
			continue
		d.vitals.step(VitalsActivity.of_dragon(d), ratios, dt)
		_grow(player, dt)
		# The tracker takes a downward speed: the impact speed counts down.
		var impact := player.fall.observe(d.motion.mode, -Vitals.impact_speed(d.def, d.motion.velocity))
		if impact > 0.0:
			player.last_fall_impact = impact
			d.vitals.damage(Vitals.fall_damage(d.def, impact), ratios)
		if d.vitals.dead:
			_update_dead(player)
			continue
		if not d.vitals.exhausted:
			player.exhausted_tick = -1
		elif player.exhausted_tick < 0:
			player.exhausted_tick = tick
		if d.eating and not d.vitals.dead and not d.is_egg():
			_feed(player, dt)


## Runs a human player's vitals for one tick (server): walking, running,
## swimming, a jump's stamina, falls, eating and drinking.
func _update_human(player: NetPlayer, ratios: WorldSettings, dt: float) -> void:
	var h := player.body as HumanBody
	if h == null:
		return
	var v := h.vitals
	if v.dead:
		_update_dead(player)
		return
	var mode := h.motion.mode
	# In the saddle it rests: the horse does the running.
	v.step(VitalsActivity.of_human(h.def, mode, 0.0 if h.is_mounted() else h.motion.horizontal_speed()), ratios, dt)
	# A jump: off the ground going up (seen the same for remote players,
	# whose body shows their reported states).
	if mode == DragonMode.AIR and player.last_mode == DragonMode.GROUND and h.motion.velocity.y > 1.0:
		v.spend_stamina(h.def.jump_stamina, ratios)
	player.last_mode = mode
	var impact := player.fall.observe(mode, -Vitals.impact_speed(h.def, h.motion.velocity))
	if impact > 0.0:
		player.last_fall_impact = impact
		v.damage(Vitals.fall_damage(h.def, impact), ratios)
	if v.dead:
		_update_dead(player)
		return
	if not v.exhausted:
		player.exhausted_tick = -1
	elif player.exhausted_tick < 0:
		player.exhausted_tick = tick
	# Whole in-game days alive give XP, as a dragon's age does.
	var old_days := h.days
	h.days += GrowthRules.age_step(dt, world.clock.rate(), 1.0, world.clock.day_length)
	var days := LevelRules.days_crossed(old_days, h.days)
	if days > 0:
		give_xp(player, LevelRules.days_xp(days), "%d day%s survived" % [days, "" if days == 1 else "s"])
	if h.input.eat or (not h.simulated and player.last_state != null and player.last_state.eating):
		_feed(player, dt)


## Ages a living player's dragon by one tick and moves it to the next stage
## when it is old enough (server).
func _grow(player: NetPlayer, dt: float) -> void:
	var d := player.dragon
	var old_age := d.age_days
	d.age_days += GrowthRules.age_step(dt, world.clock.rate(), settings.growth_speed, world.clock.day_length)
	if d.wobbling:
		d.age_days += GrowthRules.rock_step(d.stage, dt, world.clock.rate(), settings.growth_speed, world.clock.day_length)
	var days := LevelRules.days_crossed(old_age, d.age_days)
	if days > 0:
		give_xp(player, LevelRules.days_xp(days), "%d day%s survived" % [days, "" if days == 1 else "s"])
	var next := GrowthRules.next_stage(d.stage)
	if next != null and d.age_days >= next.from_day:
		var stage := set_player_age(player.peer_id, d.age_days)
		if stage != null:
			give_xp(player, LevelRules.stage_xp(), "grew into a %s" % stage.display_name.to_lower())


## Sets a player's age (days) and stage to match it, telling every peer
## (server). Returns the stage.
func set_player_age(peer: int, days: float) -> GrowthStageDef:
	var player: NetPlayer = players.get(peer)
	if player == null:
		return null
	var d := player.dragon
	d.age_days = maxf(days, 0.0)
	var stage := GrowthRules.stage_for(d.age_days)
	if stage.id != d.stage.id:
		d.set_stage(stage)
		player.move_check = MoveCheck.for_body(d)
		print("[life] %s grew: %s (day %.1f)" % [player.player_name, stage.id, d.age_days])
		if config.mode != NetConfig.Mode.SINGLEPLAYER:
			dragon_stage.rpc(d.net_id, String(stage.id))
	if not d.simulated:
		# The owner keeps a copy of its age (for its HUD and `age`).
		player_age.rpc_id(peer, d.age_days)
	return stage


## Moves an NPC dragon to another life stage, telling every peer (server).
func set_npc_stage(d: Dragon, stage: GrowthStageDef) -> void:
	if stage == null or stage.id == d.stage.id:
		return
	d.set_stage(stage)
	if config.mode != NetConfig.Mode.SINGLEPLAYER:
		dragon_stage.rpc(d.net_id, String(stage.id))


## Server: dragon `d` becomes body `species` with `elements` (Phase 31: a
## hybrid young or mate, a player taking over its young), on every peer.
func set_dragon_kind(d: Dragon, species: DragonDef, elements: Array[StringName]) -> void:
	d.set_kind(species, elements)
	var player: NetPlayer = players.get(d.owner_peer)
	if player != null and player.dragon == d:
		player.move_check = MoveCheck.for_body(d)
	if config.mode != NetConfig.Mode.SINGLEPLAYER:
		dragon_kind.rpc(d.net_id, String(d.species.id), LineageRules.write(d.elements))


## Makes a player's dragon a fresh egg where it stands: age 0, full bars,
## still (server).
func make_egg(peer: int) -> bool:
	var player: NetPlayer = players.get(peer)
	var egg := GrowthRules.egg()
	if player == null or egg == null:
		return false
	var d := player.dragon
	combat.drop(player)
	set_player_age(peer, egg.from_day)
	d.vitals.reset()
	d.experience.clear()
	_upgrades_changed(player)
	player.respawn_tick = -1
	player.exhausted_tick = -1
	player.effects.clear()
	d.effects.clear()
	player.fall.clear()
	# On the ground under where it was (an egg in the air would fall).
	teleport_player(peer, combat.ground_below(d.global_position + Vector3.UP * 0.5))
	if not d.simulated:
		vitals.rpc_id(peer, d.vitals.pack())
	print("[life] %s is an egg" % player.player_name)
	return true


## Real seconds until `d` (an egg) hatches, or INF. On a client the age is
## the owner's own copy, kept running between the server's updates.
func hatch_seconds_left(d: Dragon) -> float:
	if d == null or not d.is_egg() or world == null:
		return INF
	var clock := world.clock
	return GrowthRules.seconds_until(d.age_days, GrowthRules.hatch_day(d.stage), clock.rate(), settings.growth_speed, clock.day_length)


## Client: the local dragon's age copy runs on as the server's does (the
## server's word comes with `player_age`; stages with `dragon_stage`).
func _age_local(dt: float) -> void:
	var d := local_dragon
	if d.vitals.dead:
		return
	d.age_days += GrowthRules.age_step(dt, world.clock.rate(), settings.growth_speed, world.clock.day_length)
	if d.wobbling:
		d.age_days += GrowthRules.rock_step(d.stage, dt, world.clock.rate(), settings.growth_speed, world.clock.day_length)


## A dead player's dragon: start the countdown when it has just died (from
## any cause, commands too), bring it back when it runs out (server).
func _update_dead(player: NetPlayer) -> void:
	var v := player.body.vitals
	player.exhausted_tick = -1
	if player.respawn_tick < 0:
		player.respawn_tick = tick + roundi(RESPAWN_SECONDS * Engine.physics_ticks_per_second)
		player.deaths += 1
		print("[vitals] %s died" % player.player_name)
	v.respawn_in = maxf(float(player.respawn_tick - tick) / Engine.physics_ticks_per_second, 0.0)
	if tick >= player.respawn_tick:
		respawn_player(player.peer_id)


## Starts a player's next life (server): a dead dragon leaves its body where
## it fell; the player starts again at the start stage (a new egg in its
## species' nest; with `--start=adult` an adult at the spawn point) with
## full vitals. Also brings back a living dragon (commands).
func respawn_player(peer: int) -> void:
	var player: NetPlayer = players.get(peer)
	if player == null:
		return
	if player.dragon == null:
		_respawn_human(player)
		return
	var d := player.dragon
	var v := d.vitals
	var died := v.dead
	if v.dead and not d.is_egg():
		make_dragon_corpse(d.species, d.global_position, d.motion.yaw, d.size())
	combat.drop(player)
	player.respawn_tick = -1
	player.exhausted_tick = -1
	player.effects.clear()
	d.effects.clear()
	player.fall.clear()
	# Bloodline: a dead dragon lives on as the oldest of its young.
	var heir := brood.take_heir(player.player_name) if died else {}
	var lines := PackedStringArray()
	if not heir.is_empty():
		var stage := set_player_age(peer, heir["age"])
		_take_over(d, heir)
		var inherited := LevelRules.heir_xp(d.experience.xp)
		d.experience.clear()
		d.experience.xp = inherited
		_upgrades_changed(player)
		player.generation = BloodlineRules.next_generation(player.generation, true)
		lines = _continue_lines(player.player_name, stage, player.generation)
		teleport_player(peer, heir["position"])
		print("[life] %s lives on as its young: %s, generation %d" % [player.player_name, stage.id, player.generation])
	else:
		var start := start_stage()
		# A new line starts as the type it chose, pure (Phase 31).
		var chosen := DragonDef.load_by_id(player.chosen) if player.chosen != &"" else d.species
		set_dragon_kind(d, chosen, [chosen.element_id()] as Array[StringName])
		set_player_age(peer, start.from_day)
		v.reset()
		d.experience.clear()
		_upgrades_changed(player)
		if died:
			var kept_by := _nest_keeper(player.player_name)
			var had_nest := _give_up_nest(player.player_name)
			lines = BloodlineRules.new_line_lines(start, d.species, starts_in_nest(start), had_nest, player.generation, kept_by)
			player.generation = BloodlineRules.next_generation(player.generation, false)
		teleport_player(peer, new_life_point(d.species, start, peer))
		print("[life] %s starts again: %s%s" % [player.player_name, start.id, " in the nest" if starts_in_nest(start) else ""])
	if not d.simulated:
		# Tell the owner at once that it is alive again.
		vitals.rpc_id(peer, v.pack())
	if not lines.is_empty():
		nesting.tell(peer, lines)


## A human player's next life (server): full vitals at the gate of the
## held castle nearest where it fell.
func _respawn_human(player: NetPlayer) -> void:
	var b := player.body
	player.respawn_tick = -1
	player.exhausted_tick = -1
	player.effects.clear()
	player.fall.clear()
	b.vitals.reset()
	(b as HumanBody).days = 0.0  # its XP stays: a soldier's record
	var spot := human_spawn_point(b.global_position)
	teleport_player(player.peer_id, spot["position"])
	if not b.simulated:
		vitals.rpc_id(player.peer_id, b.vitals.pack())
	print("[life] %s starts again at %s" % [player.player_name, spot["castle"] if spot["castle"] != &"" else "the world spawn"])


## Where a human player starts (server): {position, yaw, castle}: outside
## the gate of the held (not cleared, not empty) castle nearest `near` (default: the
## world spawn) within HUMAN_CASTLE_RANGE, facing away from it; else the
## world spawn (castle &"").
func human_spawn_point(near: Vector3 = Vector3.INF) -> Dictionary:
	if near == Vector3.INF:
		near = _spawn_point(0)
	var sites := world.castle_sites()
	for site: CastleSite in sites.near(near, HUMAN_CASTLE_RANGE) if sites != null else []:
		var g := fauna.garrisons.garrison_of(site) if fauna.garrisons != null else null
		if g != null and not g.is_held():
			continue
		var at := HumanBrain.gate_point(site, HUMAN_GATE_OUT)
		var ground := combat.ground_below(Vector3(at.x, world.shape.height_at(at.x, at.z) + 2.0, at.z))
		var away := Vector3(at.x - site.centre.x, 0.0, at.z - site.centre.z)
		var yaw := atan2(-away.x, -away.z) if away != Vector3.ZERO else 0.0
		return {"position": ground + Vector3.UP * 0.2, "yaw": yaw, "castle": site.id}
	return {"position": _spawn_point(_players_joined), "yaw": PI * 0.75, "castle": &""}


## A player's dragon takes over a young dragon of its nest (`heir`, from
## BroodService.take_heir): full bars but its health and hunger.
func _take_over(d: Dragon, heir: Dictionary) -> void:
	# It becomes its young's body and elements (Phase 31: any species or hybrid).
	if heir.has("species") and DragonDef.exists(heir["species"]):
		var els: Array[StringName] = heir.get("elements", [] as Array[StringName])
		set_dragon_kind(d, DragonDef.load_by_id(heir["species"]), els)
	var v := d.vitals
	v.reset()
	var health := float(heir.get("health", -1.0))
	if health >= 0.0:
		v.health.set_value(clampf(health, 1.0, v.health.max_value))
	v.food.set_value(v.food.max_value * BloodlineRules.food_share(float(heir.get("hunger", 0.0)), d.is_egg()))
	d.motion.yaw = float(heir.get("yaw", d.motion.yaw))


## A player's line ended: its built nest is given up (its mate leaves with
## it); one it shares stays with the other of the pair. Whether it had one.
func _give_up_nest(owner: String) -> bool:
	var n := nesting.nest_of(owner)
	if n == null:
		return false
	if n.has_partner():
		nesting.leave(owner)
		return true
	print("[life] %s's nest %d is given up" % [owner, n.id])
	nesting.remove(n.id)
	return true


## The other one of the pair whose nest a player shares ("" = none).
func _nest_keeper(player_name: String) -> String:
	var n := nesting.nest_of(player_name)
	return n.other_of(player_name) if n != null else ""


## A player lives on as its young: the HUD lines. A mate of the nest
## becomes its parent (it leaves when the player is grown: MateService).
func _continue_lines(p_name: String, stage: GrowthStageDef, generation: int) -> PackedStringArray:
	var n := nesting.nest_of(p_name)
	if n != null and n.has_mate():
		n.mate["parent_of"] = p_name
		nesting.mark_changed()
	return BloodlineRules.continue_lines(stage, generation, n != null and n.has_mate(), n.other_of(p_name) if n != null else "")


## The stage new players and new lives start at (`--start`, default egg).
func start_stage() -> GrowthStageDef:
	var stage := GrowthRules.by_id(config.start_stage)
	return stage if stage != null else GrowthRules.adult(GrowthRules.stages())


## Eggs and the youngest (the stage's `starts_in_nest`) start in their
## species' nest.
static func starts_in_nest(stage: GrowthStageDef) -> bool:
	return stage.is_egg or stage.starts_in_nest


## Where a player (`peer`, 0 = not yet in the game) of `species` starts a
## life at `stage`: in its nest, beside siblings' eggs, or at the spawn
## point (also when the species has no nest within range).
func new_life_point(species: DragonDef, stage: GrowthStageDef, peer: int = 0) -> Vector3:
	var nest := world.nests.ground_of(species) if starts_in_nest(stage) else Vector3.INF
	if nest == Vector3.INF:
		return _spawn_point(_players_joined if peer == 0 else 0)
	# Siblings already in the nest: take the next free place.
	var taken := 0
	for other: NetPlayer in players.values():
		if other.peer_id == peer or other.dragon == null or other.dragon.species.id != species.id:
			continue
		var p := other.dragon.global_position
		if Vector2(p.x - nest.x, p.z - nest.z).length() < NestModel.RING_INNER:
			taken += 1
	var at := Vector2(nest.x, nest.z) + NestSites.egg_offset(taken)
	return Vector3(at.x, world.shape.height_at(at.x, at.y) + 0.5, at.y)


## One tick of eating or drinking for a dragon holding the eat key
## (server): food in reach of its mouth first, else water.
func _feed(player: NetPlayer, dt: float) -> void:
	# A human (no dragon) eats the same food, with no ability bar to fill.
	var d := player.dragon
	var b := player.body
	var v := b.vitals
	var eat_rate := v.def.eat_rate
	var mouth := b.mouth()
	var slack := 0.0 if b.simulated else FeedRules.REACH_SLACK
	var item := world.items.nearest(mouth, FeedRules.FOOD_REACH + slack, FoodItems.FOOD)
	if item != null:
		player.last_feed = "food:%s" % item.def.id
		var item_energy := d.def.energy_for_item(item) if d != null else 0.0
		if not FeedRules.wants(v, item.def, item_energy):
			return  # full: leave it
		var share := minf(FeedRules.portions_per_tick_for(v, item.def, item_energy, eat_rate, dt) / maxf(item.portions, 0.001), item.left)
		_fed_xp(player, FeedRules.take_in(v, item.def, item_energy, share * item.portions))
		item.left -= share
		item.version += 1
		if item.left <= 0.0001:
			remove_food(item.id)
		return
	if _feed_on_store(player, mouth, eat_rate, dt):
		return
	if _feed_on_field(player, mouth, eat_rate, dt):
		return
	var plant := plants.nearest(mouth, FeedRules.FOOD_REACH + slack) if plants != null else {}
	if not plant.is_empty():
		var pdef: FloraDef = plant["def"]
		var food := FoodDef.load_by_id(pdef.food)
		var now := server_seconds()
		player.last_feed = "plant:%s" % pdef.id
		if food == null or not harvest.can_eat(plant["key"], pdef, now):
			player.last_feed = "plant:%s:bare" % pdef.id
			return
		var plant_energy := d.def.energy_per_portion(food.id) if d != null else 0.0
		if not FeedRules.wants(v, food, plant_energy):
			return
		var servings := harvest.take(plant["key"], pdef, FeedRules.portions_per_tick_for(v, food, plant_energy, eat_rate, dt), now)
		_fed_xp(player, FeedRules.take_in(v, food, plant_energy, servings))
	elif FeedRules.can_drink(mouth, world.shape.water_depth_at(mouth.x, mouth.z)):
		player.last_feed = "water"
		v.water.add(v.def.drink_rate * dt)
	else:
		player.last_feed = "nothing"


## Eating a farm's field plot under the mouth (docs/design/farms.md,
## "Phase 26"): a growing or ripe crop is food; eaten bare, it is stubble.
## True when the mouth is over a plot with food on it.
func _feed_on_field(player: NetPlayer, mouth: Vector3, eat_rate: float, dt: float) -> bool:
	var fw := fauna.farm_work
	if fw == null:
		return false
	var at := fw.plot_at(mouth, world.shape.height_at(mouth.x, mouth.z))
	if at.is_empty():
		return false
	var w := fw.work_of(at[0])
	var s := w.plots[int(at[1])]
	var left := FieldRules.portions(s)
	if left <= 0.0:
		return false
	var crop := CropDef.by_id(s.crop)
	var food := FoodDef.load_by_id(crop.food) if crop != null else null
	if food == null:
		return false
	player.last_feed = "crop:%s" % crop.id
	var d := player.dragon
	var v := player.body.vitals
	var energy := d.def.energy_per_portion(food.id) if d != null else 0.0
	if not FeedRules.wants(v, food, energy):
		return true  # full: leave it
	var took := w.eat(int(at[1]), FeedRules.portions_per_tick_for(v, food, energy, eat_rate, dt), ProduceRules.hours_of(world.clock))
	_fed_xp(player, FeedRules.take_in(v, food, energy, took))
	return true


## A dragon raiding a farm's store (docs/design/farms.md, "Phase 27"):
## the mouth in a broken barn, or at the door of a standing one for a
## dragon small enough to go in. Each tick eats off the most filling edible
## good. True when the mouth is at a store (even an empty one).
func _feed_on_store(player: NetPlayer, mouth: Vector3, eat_rate: float, dt: float) -> bool:
	var d := player.dragon
	var fw := fauna.farm_work
	if d == null or fw == null:
		return false  # only dragons raid stores
	var site := farm_buildings.site_near(mouth, StoreRaid.REACH)
	if site == null or not StoreRaid.at_store(site, mouth, d.def):
		return false
	var w := fw.work_of(site)
	var list := w.store.edible()
	if list.is_empty():
		player.last_feed = "store:empty"
		return true
	var good := GoodDef.by_id(list[0])
	var food := FoodDef.load_by_id(good.food)
	player.last_feed = "store:%s" % good.id
	var v := player.body.vitals
	var energy := d.def.energy_per_portion(food.id)
	if not FeedRules.wants(v, food, energy):
		return true  # full: leave it
	var got := w.store_bite(FeedRules.portions_per_tick_for(v, food, energy, eat_rate, dt))
	_fed_xp(player, FeedRules.take_in(v, food, energy, float(got[1])))
	return true


func _fed_xp(player: NetPlayer, food: float) -> void:
	if food > 0.0:
		give_xp(player, LevelRules.food_xp(food), "", false)


# --- Sound cues ----------------------------------------------------------------

## Server: sound `id` happened at `at` (a source of `size`; loudness 0..1).
## Plays it here when this machine has a player who can hear it, and sends
## it, unreliable, to every client whose dragon is within its reach. The
## owner of `except` (a peer; 0 = nobody) is left out: it makes that sound
## itself (its own hurt grunt). Things every machine already knows of
## (body sounds, shots) are not cued: each plays them itself.
func cue(id: StringName, at: Vector3, loudness: float = 1.0, size: float = 1.0, except: int = 0) -> void:
	if not is_server():
		return
	var def := SoundDef.load_by_id(id)
	if def == null:
		return
	var reach := SoundCueRules.reach(def, size)
	var listeners := {}
	for player: NetPlayer in players.values():
		if player.body.simulated:
			if player.peer_id != except and SoundCueRules.hears(at, player.body.global_position, reach):
				cues.play_at(id, at, loudness, size)
		else:
			listeners[player.peer_id] = player.body.global_position
	for peer in SoundCueRules.hearers(at, reach, listeners, except):
		sound_cue.rpc_id(peer, String(id), at, loudness, size)


## Server: sound `id` for player `peer` alone (level up, the egg getting cold).
func cue_for(peer: int, id: StringName, loudness: float = 1.0) -> void:
	if not is_server() or peer == 0 or not SoundDef.exists(id):
		return
	if peer == multiplayer.get_unique_id():
		cues.play_flat(id, loudness)
	elif players.has(peer):
		sound_for.rpc_id(peer, String(id), loudness)


## Server: sound `id` at `at` for player `peer` alone, wherever it is (a
## war horn sounding from a castle's way).
func cue_heard_by(peer: int, id: StringName, at: Vector3, loudness: float = 1.0) -> void:
	if not is_server() or peer == 0 or not SoundDef.exists(id):
		return
	if peer == multiplayer.get_unique_id():
		cues.play_at(id, at, loudness, 1.0)
	elif players.has(peer):
		sound_cue.rpc_id(peer, String(id), at, loudness, 1.0)


## Server: what the save knows of player `p_name` when it was last seen
## ({} for none): XP, vitals, where it was.
func saved_player(p_name: String) -> Dictionary:
	return _saved_players.get(p_name, {})


## Server: a hit and (gated) cry or grunt at most every `every` s per `key`.
func cue_gated(key: Variant, every: float, id: StringName, at: Vector3, loudness: float = 1.0, size: float = 1.0, except: int = 0) -> void:
	if cue_gate.allow(key, server_seconds(), every):
		cue(id, at, loudness, size, except)


## Any machine: plays sound `id` at `at` here if the local player can hear
## it (the shots each machine flies itself). No network.
func play_local(id: StringName, at: Vector3, loudness: float = 1.0, size: float = 1.0) -> void:
	if id == &"" or local_body == null:
		return
	var def := SoundDef.load_by_id(id)
	if def != null and SoundCueRules.hears(at, local_body.global_position, SoundCueRules.reach(def, size)):
		cues.play_at(id, at, loudness, size)


@rpc("authority", "call_remote", "unreliable")
func sound_cue(id: String, at: Vector3, loudness: float, size: float) -> void:
	cues.play_at(StringName(id), at, loudness, size)


@rpc("authority", "call_remote", "reliable")
func sound_for(id: String, loudness: float) -> void:
	cues.play_flat(StringName(id), loudness)


# --- Blood -------------------------------------------------------------------

## Server: a body (`key`, e.g. "d5" or "c12") at `at` lost `lost` health:
## a burst of blood, at most every BloodRules.EVERY s per body, shown here
## when this machine has a player near and sent, unreliable, to every client
## whose dragon is within BloodRules.RANGE. `size`: 1 = an adult dragon.
func blood(key: String, at: Vector3, lost: float, size: float) -> void:
	if not is_server() or lost <= 0.0:
		return
	if not cue_gate.allow("blood " + key, server_seconds(), BloodRules.EVERY):
		return
	var viewers := {}
	var here := false
	for player: NetPlayer in players.values():
		if player.body.simulated:
			here = here or BloodRules.sees(at, player.body.global_position)
		else:
			viewers[player.peer_id] = player.body.global_position
	if here:
		_show_blood(at, lost, size)
	for peer in BloodRules.seen_by(at, viewers):
		blood_burst.rpc_id(peer, at, lost, size)


## Bursts of blood shown on this machine (for tests).
var blood_shown := 0


func _show_blood(at: Vector3, lost: float, size: float) -> void:
	blood_shown += 1
	if world != null and world.blood != null:
		world.blood.burst(at, lost, size)


@rpc("authority", "call_remote", "unreliable")
func blood_burst(at: Vector3, lost: float, size: float) -> void:
	_show_blood(at, lost, size)


## A melee blow by `attacker` (a dragon's bite or claw, `strike` an
## AttackPose.Kind) took `lost` health from `target` (a PlayerBody or a
## Creature) (server): the peers in blood range see its impact
## (docs/design/attack_anims.md).
func impact(attacker: PlayerBody, target: Object, lost: float, strike: int) -> void:
	if not is_server() or lost <= 0.0 or attacker == null or target == null:
		return
	var kind := ImpactFx.Target.BODY
	var id := 0
	var at := Vector3.ZERO
	if target is PlayerBody:
		id = (target as PlayerBody).net_id
		at = (target as PlayerBody).global_position
	elif target is Creature:
		kind = ImpactFx.Target.CREATURE
		id = (target as Creature).id
		at = (target as Creature).position
	else:
		return
	var here := false
	for player: NetPlayer in players.values():
		if player.body.simulated:
			here = here or BloodRules.sees(at, player.body.global_position)
		elif BloodRules.sees(at, player.body.global_position):
			impact_seen.rpc_id(player.peer_id, attacker.net_id, kind, id, lost, strike)
	if here:
		impacts.add(attacker.net_id, kind, id, lost, strike)


@rpc("authority", "call_remote", "unreliable")
func impact_seen(attacker_id: int, kind: int, id: int, lost: float, strike: int) -> void:
	impacts.add(attacker_id, kind, id, lost, strike)


# --- Levelling (server) ------------------------------------------------------

## Gives a player's body `amount` XP times the world's `xp_gain`, telling
## its owner on a new level. `why` is printed when given (big gains);
## `loud` false keeps the steady trickle from eating quiet. Returns the XP given.
func give_xp(player: NetPlayer, amount: float, why: String = "", loud: bool = true) -> float:
	var body := player.body
	if body.vitals.dead or amount <= 0.0:
		return 0.0
	var gain := amount * settings.xp_gain
	if gain <= 0.0:
		return 0.0
	var exp := body.experience
	var before := exp.level()
	exp.xp += gain
	var after := exp.level()
	if loud and why != "":
		print("[xp] %s +%.1f (%s): %.1f" % [player.player_name, gain, why, exp.xp])
	if after > before:
		print("[xp] %s reached level %d" % [player.player_name, after])
		cue_for(player.peer_id, &"level_up")
		if player.dragon == null:
			nesting.tell(player.peer_id, PackedStringArray(["Level %d!" % after]), true)
		else:
			var points := LevelRules.points(exp.xp) - LevelRules.points(LevelRules.xp_for_level(before))
			nesting.tell(player.peer_id, PackedStringArray(["Level %d! You have %d new upgrade point%s: press %s to spend %s." % [after, points,
					"" if points == 1 else "s", InputDefaults.key_name("upgrades"), "it" if points == 1 else "them"]]), true)
		player.sent_xp = -1.0  # tell the client at once
	return gain


## Gives XP to the player whose body has `net_id` (no-op for NPCs).
func give_xp_to_body(net_id: int, amount: float, why: String) -> float:
	for player: NetPlayer in players.values():
		if player.body.net_id == net_id:
			return give_xp(player, amount, why)
	return 0.0


## Gives XP to every owner of `n` who is in the game (raising young).
func give_family_xp(n: BuiltNest, amount: float, why: String) -> void:
	var names := n.owners()
	for player: NetPlayer in players.values():
		if player.player_name in names:
			give_xp(player, amount, why)


## Sets a player's XP as it is (server; the console's `xp set`).
func set_player_xp(peer: int, xp: float) -> void:
	var player: NetPlayer = players.get(peer)
	if player == null:
		return
	player.body.experience.xp = maxf(xp, 0.0)
	player.sent_xp = -1.0


## Buys the next rank of upgrade `id` for a player's dragon (server).
## Returns what happened, for the console and the owner's HUD.
func buy_upgrade(peer: int, id: StringName) -> String:
	var player: NetPlayer = players.get(peer)
	if player == null:
		return "no player"
	var d := player.dragon
	if d.vitals.dead:
		return "Dead dragons buy nothing"
	var up := UpgradeRules.by_id(id)
	var why := UpgradeRules.refusal(up, d.experience.xp, d.experience.upgrades, d.species.ability != &"")
	if why != "":
		return why
	d.experience.upgrades = UpgradeRules.bought(up, d.experience.upgrades)
	_upgrades_changed(player)
	var rank := int(d.experience.upgrades[String(id)])
	print("[xp] %s bought %s rank %d" % [player.player_name, id, rank])
	return "%s rank %d (%d point%s left)" % [up.display_name, rank, upgrade_points(d), "" if upgrade_points(d) == 1 else "s"]


## The local player buys the next rank of `id`: at once on the server
## (returns the answer), else asked of the server (returns "", the answer
## comes as a HUD line). Used by the upgrade screen and the console.
func ask_upgrade(id: StringName) -> String:
	if is_server():
		return buy_upgrade(multiplayer.get_unique_id(), id)
	if _is_connected():
		request_upgrade.rpc_id(1, String(id))
	return ""


## Takes back every upgrade of a player's dragon (server; the console).
func reset_upgrades(peer: int) -> void:
	var player: NetPlayer = players.get(peer)
	if player != null:
		player.dragon.experience.upgrades = {}
		_upgrades_changed(player)


## Points `d` may still spend.
func upgrade_points(d: Dragon) -> int:
	return UpgradeRules.points_left(d.experience.xp, d.experience.upgrades)


## A player's ranks changed: new numbers, and its client hears of them.
func _upgrades_changed(player: NetPlayer) -> void:
	player.dragon.regrow()
	player.move_check = MoveCheck.for_body(player.dragon)
	player.upgrades_dirty = true
	if not player.body.simulated:
		_send_upgrades(player)
	if config.mode != NetConfig.Mode.SINGLEPLAYER:
		# Every peer draws it at its size (Tough hide makes a dragon bigger).
		dragon_ranks.rpc(player.dragon.net_id, player.dragon.experience.upgrades)


func _send_upgrades(player: NetPlayer) -> void:
	player.upgrades_dirty = false
	player_upgrades.rpc_id(player.peer_id, player.dragon.experience.upgrades)


## A client asks to buy the next rank of an upgrade; the answer comes as a
## HUD line (and `player_upgrades` when it was bought).
@rpc("any_peer", "call_remote", "reliable")
func request_upgrade(id: String) -> void:
	if not is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	nesting.tell(peer, PackedStringArray([buy_upgrade(peer, StringName(id))]))


## The server's word on the local dragon's upgrade ranks.
@rpc("authority", "call_remote", "reliable")
func player_upgrades(ranks: Dictionary) -> void:
	if local_dragon != null:
		local_dragon.experience.from_dict({"xp": local_dragon.experience.xp, "upgrades": ranks})
		local_dragon.regrow()


## The server's word on the local body's XP.
@rpc("authority", "call_remote", "reliable")
func player_xp(xp: float) -> void:
	if local_body != null:
		local_body.experience.xp = xp


## Puts a food item in the world (server). Clients near it hear of it
## from EntitySync.
func spawn_food(def: FoodDef, pos: Vector3, left: float = 1.0) -> FoodItem:
	var item := FoodItem.new(_next_item_id, def, pos, left)
	return add_item(item)


## Puts a dead dragon of `def` at `pos` (the ground under its feet), lying
## facing `yaw` (server): meat by size, rots like an animal. Its own species
## gets `same_type_energy` from eating it. Returns the item.
func make_dragon_corpse(def: DragonDef, pos: Vector3, yaw: float = 0.0, size: float = 1.0) -> FoodItem:
	var food := FoodDef.load_by_id(&"dragon_meat")
	if food == null:
		return null
	var item := FoodItem.new(0, food, pos)
	item.dragon_type = def.id
	item.scale = size
	item.yaw = yaw
	item.portions = def.corpse_meat * pow(size, 3.0) / maxf(food.food, 0.001)
	item.rot_at = world.clock.seconds + def.corpse_rot_seconds
	item.parts = PartRules.whole(def)
	add_item(item)
	print("[food] a dead %s dragon at %s" % [def.id, pos.round()])
	return item


## Puts a loose dragon part at `pos` (server): from a `species` dragon
## `size` times an adult, lying facing `yaw`. It is not food and does not rot.
func make_part(part: PartDef, species: DragonDef, pos: Vector3, size: float = 1.0, yaw: float = 0.0) -> FoodItem:
	var item := FoodItem.new(0, null, pos)
	item.part = part.id
	item.part_of = species.id
	item.scale = size
	item.yaw = yaw
	return add_item(item)


## Puts a loose thing (dry grass, a stick) at `pos` (server), lying
## along `yaw`. It is not food and does not rot.
func make_thing(thing: ThingDef, pos: Vector3, yaw: float = 0.0) -> FoodItem:
	var item := FoodItem.new(0, null, pos)
	item.thing = thing.id
	item.yaw = yaw
	return add_item(item)


## Gives an item record an id and puts it in the world (server).
func add_item(item: FoodItem) -> FoodItem:
	item.id = _next_item_id
	_next_item_id += 1
	world.items.put(item)
	return item


func remove_food(id: int) -> void:
	world.items.remove(id)


## Seconds since this session started (server clock for regrowth).
func server_seconds() -> float:
	return float(tick) / Engine.physics_ticks_per_second


## Sends each remote player its own body's vitals (server).
func _send_vitals() -> void:
	for player: NetPlayer in players.values():
		if not player.body.simulated:
			vitals.rpc_id(player.peer_id, player.body.vitals.pack())
			var status := PlayerStatusPack.of(player.effects)
			if not status.is_clear() or player.status_sent:
				status_seen.rpc_id(player.peer_id, status.pack())
				player.status_sent = not status.is_clear()
			if player.dragon != null and player.upgrades_dirty:
				_send_upgrades(player)
			var xp := player.body.experience.xp
			if xp != player.sent_xp or tick - player.sent_xp_tick >= XP_RESEND_TICKS:
				player.sent_xp = xp
				player.sent_xp_tick = tick
				player_xp.rpc_id(player.peer_id, xp)


@rpc("authority", "call_remote", "unreliable_ordered", CHANNEL_VITALS)
func vitals(bytes: PackedByteArray) -> void:
	if local_body != null:
		local_body.vitals.apply_packed(bytes)


## The server's statuses of this client's body (burning, wet), for the HUD.
## Reliable: the last one (all clear) must not be lost.
@rpc("authority", "call_remote", "reliable")
func status_seen(bytes: PackedByteArray) -> void:
	_remote_status.apply_packed(bytes)


## Burning and wet seconds left on the local player's body: the server's
## own record on a server, the copy it sent on a client.
func local_status() -> PlayerStatusPack:
	if is_server():
		var player: NetPlayer = players.get(multiplayer.get_unique_id())
		return PlayerStatusPack.of(player.effects if player != null else null)
	return _remote_status


# --- Saves (server) ----------------------------------------------------------

## Loads the save named in the config, or prepares a new one. Its seed wins.
func _open_save() -> Error:
	world_save = WorldSave.named(config.save_name)
	if not world_save.exists():
		world_save.world_seed = config.world_seed
		# A new world: the difficulty and mode chosen for it (start menu).
		var chosen := WorldSettings.new()
		chosen.from_dict(config.world_settings)
		world_save.settings = chosen.to_dict()
		print("[save] new world %s (seed %d)" % [config.save_name, config.world_seed])
		return OK
	var r := WorldSave.read(world_save.dir)
	if r.has("error"):
		push_error("Cannot load save %s: %s" % [config.save_name, r["error"]])
		world_save = null
		return ERR_FILE_CORRUPT
	world_save = r["save"]
	if world_save.world_seed != config.world_seed and Cmdline.user_args().has("seed"):
		print("[save] %s has seed %d; --seed=%d ignored" % [config.save_name, world_save.world_seed, config.world_seed])
	config.world_seed = world_save.world_seed
	# The save knows what lives start as and which dragon its player is,
	# unless the command line says otherwise.
	if not config.was_given("start") and GrowthRules.by_id(StringName(world_save.start_stage)) != null:
		config.start_stage = StringName(world_save.start_stage)
	var record: Dictionary = world_save.players.get(config.player_name, {})
	if not config.was_given("dragon") and not str(record.get("chosen", record.get("dragon", ""))).is_empty():
		config.dragon_type = StringName(record.get("chosen", record["dragon"]))
	print("[save] loaded ", world_save.describe())
	return OK


func _apply_save() -> void:
	if world_save == null:
		return
	settings.from_dict(world_save.settings)
	world.clock.seconds = world_save.world_seconds
	world.clock.time_scale = world_save.time_scale
	world.weather.from_dict(world_save.weather)
	world.storm.from_dict(world_save.storm)
	if fires.field != null:
		fires.field.from_save(world_save.fire)
	world.edits.add_many(EditLog.unpack_all(world_save.edits))
	for e: Variant in world_save.entities:
		var item := FoodItem.from_dict(e) if e is Dictionary else null
		if item != null:
			add_item(item)
	nesting.from_save(world_save.nests)
	if fauna.garrisons != null:
		fauna.garrisons.from_save(world_save.castles)
	if fauna.farm_animals != null:
		fauna.farm_animals.from_save(world_save.farms)
	if fauna.farm_work != null:
		fauna.farm_work.from_save(world_save.farms)
	fauna.empty_old_farms()
	castle_walls.from_save(world_save.castles)
	farm_buildings.from_save(world_save.farms)
	raids.from_save(world_save.castles)
	_saved_players = world_save.players.duplicate(true)


## Writes the world to its save folder. Returns a message.
func save_world(auto: bool = false) -> String:
	if world_save == null:
		return "This game is not saved (no save name, or not the server)"
	for player: NetPlayer in players.values():
		_remember_player(player)
	world_save.world_seed = world.world_seed
	world_save.settings = settings.to_dict()
	world_save.world_seconds = world.clock.seconds
	world_save.time_scale = world.clock.time_scale
	world_save.weather = world.weather.to_dict()
	world_save.storm = world.storm.to_dict()
	world_save.fire = fires.field.to_save() if fires.field != null else {}
	world_save.player = config.player_name if config.has_local_player() else ""
	world_save.start_stage = String(config.start_stage)
	world_save.players = _saved_players.duplicate(true)
	world_save.edits = world.edits.edit_log.pack_range(0, world.edits.edit_log.size())
	world_save.entities = []
	for item: FoodItem in world.items.items.values():
		var record := item.to_dict()
		if item.carried_by != 0:
			# Saved as dropped: on the ground below the mouth.
			var p := combat.ground_below(item.position)
			record["position"] = [p.x, p.y, p.z]
		world_save.entities.append(record)
	mates.store()
	brood.store()
	world_save.nests = nesting.to_save()
	if fauna.garrisons != null:
		world_save.castles = fauna.garrisons.to_save()
	else:
		world_save.castles = {}
	castle_walls.add_to_save(world_save.castles)
	raids.add_to_save(world_save.castles)
	world_save.farms = fauna.farm_animals.to_save() if fauna.farm_animals != null else {}
	if fauna.farm_work != null:
		fauna.farm_work.add_to_save(world_save.farms)
	farm_buildings.add_to_save(world_save.farms)
	var err := world_save.write()
	var msg := "Saved %s" % world_save.describe() if err == OK else "Saving failed (error %d)" % err
	print("[save] ", msg)
	if err == OK:
		last_saved_msec = Time.get_ticks_msec()
		_saved_tick = tick
	saved.emit(msg, auto)
	return msg


## The player's save record: its dragon's life, and its human's
## (`"human"`) once it played one; `"body"` says which it played last.
## Playing one leaves the other's record as it was.
func _remember_player(player: NetPlayer) -> void:
	var old: Dictionary = _saved_players.get(player.player_name, {})
	var d := player.dragon
	# `position`, not global_position: also works while the tree is shutting
	# down (bodies sit directly under Main, at the origin).
	if d == null:
		var record := old.duplicate()
		var h := player.body as HumanBody
		record["body"] = String(PlayerBody.KIND_HUMAN)
		# `xp` and `days` optional (absent: 0), so the players format stays 6.
		record["human"] = {"position": h.position, "yaw": h.motion.yaw, "vitals": h.vitals.to_dict(),
				"xp": snappedf(h.experience.xp, 0.001), "days": snappedf(h.days, 0.0001)}
		if h.is_mounted():
			# Optional (absent: on foot), so the players format stays 6.
			record["human"]["horse"] = {"fauna": String(h.horse.id), "scale": h.horse_scale, "health": snappedf(h.horse_health, 0.01)}
		_saved_players[player.player_name] = record
		return
	var rec := {"dragon": String(d.def.id), "elements": LineageRules.write(d.elements), "chosen": String(player.chosen), "position": d.position, "yaw": d.motion.yaw,
			"vitals": d.vitals.to_dict(), "age_days": snappedf(d.age_days, 0.0001), "generation": player.generation,
			"xp": snappedf(d.experience.xp, 0.001), "upgrades": d.experience.upgrades.duplicate(), "body": String(PlayerBody.KIND_DRAGON)}
	if old.has("human"):
		rec["human"] = old["human"]
	_saved_players[player.player_name] = rec


# --- Shared -----------------------------------------------------------------

func _create_world(world_seed: int) -> void:
	world = World.new(world_seed)
	world.name = "World"
	world.use_options(GameOptions.active())
	dragon_parent.add_child(world)
	world.items.find_dragon = func(id: int) -> Dragon: return dragons.get(id)
	if is_server():
		# Weather set from the console reaches the clients at once.
		world.weather.changed.connect(func() -> void:
			if config.mode != NetConfig.Mode.SINGLEPLAYER and _is_connected():
				sync_time.rpc(world.clock.seconds, world.clock.rate(), world.weather.to_dict(), world.storm.to_dict()))
		# So does a storm starting or stopping.
		world.storm.changed.connect(func() -> void:
			if config.mode != NetConfig.Mode.SINGLEPLAYER and _is_connected():
				sync_time.rpc(world.clock.seconds, world.clock.rate(), world.weather.to_dict(), world.storm.to_dict()))
		plants = FloraFinder.edible(world.shape, world.biomes, world.flora, world.edits.edit_log)
		plants.castles = world.castle_sites()
		plants.trees = world.ancient_trees()
		plants.farms = world.farm_sites()
		plants.roads = world.road_net()
	fauna.start(world)
	if world.farm_layer != null:
		world.farm_layer.fields = farm_fields
	combat.start(world)
	abilities.start(world)
	fires.start(world)
	patches.start(world)
	nesting.start(world)
	world_ready.emit(world)


## A farm's plot states for drawing (docs/design/farms.md, "Phase 26"): the
## server's own FarmWork; on a client the last record the server sent, or,
## before one comes, the fields worked out from the seed and the clock as
## the server does for a farm nobody touched.
func farm_fields(site: FarmSite) -> Array[PlotState]:
	if fauna.farm_work != null:
		return fauna.farm_work.work_of(site).plots
	var w: FarmWork = _client_fields.get(site.id)
	if w == null:
		w = FarmWork.of(site, world.farm_sites().plots_of(site).size())
		_client_fields[site.id] = w
	var rec: Dictionary = entities.farms.get(site.id, {}) if entities != null else {}
	if rec.has("plots"):
		if int(rec.get("version", -1)) != int(w.get_meta("told", -2)):
			w.from_save(rec)
			w.set_meta("told", int(rec.get("version", -1)))
	else:
		w.advance(ProduceRules.hours_of(world.clock))
	return w.plots


## Creates a dragon node. `simulated`: moved by its own rules here (the local
## player's own dragon) rather than by network states (a puppet).
func _make_dragon(id: int, def: DragonDef, owner: int, p_name: String, simulated: bool, stage: GrowthStageDef = null) -> Dragon:
	var d := Dragon.new(def, world, stage)
	d.name = "Dragon%d" % id
	_add_body(id, d, owner, p_name, simulated)
	return d


## Names, registers and adds a networked body under `dragon_parent`.
func _add_body(id: int, b: PlayerBody, owner: int, p_name: String, simulated: bool) -> void:
	b.net_id = id
	b.owner_peer = owner
	b.player_name = p_name
	b.simulated = simulated
	if not simulated:
		b.net_buffer = StateBuffer.new(Engine.physics_ticks_per_second)
	dragon_parent.add_child(b)
	bodies[id] = b
	if b is Dragon:
		dragons[id] = b


## This machine's own body is ready: hook it up and tell Main.
func _set_local_body(b: PlayerBody) -> void:
	local_body = b
	if b is Dragon:
		combat.attach(b)
	local_body_ready.emit(b)


## A dragon nobody owns (owner 0), moved on the server by whoever made it
## (server). Clients are told of it like any other dragon (snapshots).
## It gets an NpcDragon record (`npcs`): health, effects, who hurt it.
## `stage`: its age stage (null = adult).
func add_npc_dragon(def: DragonDef, p_name: String, pos: Vector3, yaw: float, stage: GrowthStageDef = null, kind: StringName = &"") -> Dragon:
	var id := _next_id
	_next_id += 1
	var d := _make_dragon(id, def, 0, p_name, false, stage)
	# Not a puppet of network states here: its maker writes its place each tick.
	d.net_buffer = null
	d.teleport(pos, yaw)
	var npc := NpcDragon.new(d)
	npc.kind = kind
	npcs[id] = npc
	return d


## Takes an NPC dragon out of the game (server); clients that saw it are
## told with the next snapshot.
func remove_npc_dragon(id: int) -> void:
	npcs.erase(id)
	_remove_body(id)


## The record of an NPC dragon, or null (a player's dragon, or gone).
func npc_of(d: Dragon) -> NpcDragon:
	return npcs.get(d.net_id) if d != null else null


## NPC dragons, every tick (server): burning, slow and push, health coming
## back; a dead one leaves its body and is removed. Still ones (the `npc`
## command) are moved here; the others by their services.
func _update_npcs() -> void:
	var dt := 1.0 / Engine.physics_ticks_per_second
	for npc: NpcDragon in npcs.values():
		var d := npc.dragon
		if npc.step(dt):
			if not d.is_egg():
				make_dragon_corpse(d.species, combat.ground_below(d.global_position), d.motion.yaw, d.size())
			print("[npc] %s (%s %s, dragon %d) died" % [d.player_name, d.species.id, d.stage.id, d.net_id])
			if npc.on_death.is_valid():
				npc.on_death.call()
			remove_npc_dragon(d.net_id)
		elif npc.kind == NpcDragon.KIND_STILL and npc.pilot != null:
			npc.pilot.step(Vector3.INF, false, false, dt)
			npc.show()


func _remove_body(id: int) -> void:
	var b: PlayerBody = bodies.get(id)
	if b == null:
		return
	bodies.erase(id)
	dragons.erase(id)
	b.queue_free()


# --- Server -----------------------------------------------------------------

## Creates a player and its body at a spawn point (server): a dragon of
## `def`, or a human (`kind`).
func _add_player(peer: int, p_name: String, def: DragonDef, kind: StringName = PlayerBody.KIND_DRAGON) -> NetPlayer:
	if kind == PlayerBody.KIND_HUMAN:
		return _add_human_player(peer, p_name)
	var id := _next_id
	_next_id += 1
	var local := peer == multiplayer.get_unique_id()
	var saved: Dictionary = _saved_players.get(p_name, {})
	var saved_vitals: Dictionary = saved.get("vitals", {})
	var died := float(saved_vitals.get("health", 1.0)) <= 0.0
	# The type it chose (Phase 31: its dragon may since be another species).
	var same: bool = str(saved.get("chosen", saved.get("dragon", ""))) == String(def.id)
	var resume := same and not died
	var generation := maxi(int(saved.get("generation", BloodlineRules.FIRST)), BloodlineRules.FIRST) if same else BloodlineRules.FIRST
	# Left while dead: it lives on as its oldest young (bloodline), else
	# its line ends.
	var heir := brood.take_heir(p_name) if same and died else {}
	var lines := PackedStringArray()
	# New players start at the start stage (an egg unless `--start` says otherwise).
	var start := start_stage()
	var age := float(saved.get("age_days", 0.0)) if resume else start.from_day
	if not heir.is_empty():
		age = heir["age"]
	var d := _make_dragon(id, def, peer, p_name, local, GrowthRules.stage_for(age))
	d.age_days = age
	if resume:
		# Back where it left (it waits there until terrain and edits are
		# loaded), as hungry as it was.
		d.teleport(saved["position"], saved["yaw"])
		var body := StringName(str(saved.get("dragon", def.id)))
		if DragonDef.exists(body):
			var body_def := DragonDef.load_by_id(body)
			d.set_kind(body_def, LineageRules.read(saved.get("elements"), body_def.element_id()))
		# Upgrades first: they set the bars' sizes the saved values fill.
		d.experience.from_dict(saved)
		d.regrow()
		d.vitals.from_dict(saved_vitals)
	elif not heir.is_empty():
		d.teleport(heir["position"], heir["yaw"])
		_take_over(d, heir)
		d.experience.xp = LevelRules.heir_xp(float(saved.get("xp", 0.0)))
		generation = BloodlineRules.next_generation(generation, true)
		lines = _continue_lines(p_name, d.stage, generation)
		print("[life] %s lives on as its young: %s, generation %d" % [p_name, d.stage.id, generation])
	else:
		# New, another dragon type, or left while dead: a fresh start.
		d.teleport(new_life_point(def, start), PI * 0.75)
		if same and died:
			var kept_by := _nest_keeper(p_name)
			lines = BloodlineRules.new_line_lines(start, def, starts_in_nest(start), _give_up_nest(p_name), generation, kept_by)
			generation = BloodlineRules.FIRST
	_players_joined += 1
	# No voxel viewer for remote players: VoxelLodTerrain loads full detail
	# round one viewer only (a host's would follow a client instead of its
	# own camera). The server checks terrain with World.terrain_sdf.
	var player := NetPlayer.new(peer, p_name, d)
	player.last_state = d.capture_state(id)
	player.last_server_tick = tick
	player.generation = generation
	player.chosen = def.id
	players[peer] = player
	print("[net] %s joined (peer %d, dragon %d)" % [p_name, peer, id])
	if not lines.is_empty():
		nesting.tell(peer, lines)
	return player


## Creates a player who plays a human (server): back where its human was
## (as it was), else at a castle gate (HUMAN_CASTLE_RANGE of the spawn).
func _add_human_player(peer: int, p_name: String) -> NetPlayer:
	var id := _next_id
	_next_id += 1
	var local := peer == multiplayer.get_unique_id()
	var saved: Dictionary = (_saved_players.get(p_name, {}) as Dictionary).get("human", {})
	var h := _make_human(id, HumanPlayerDef.default_def(), peer, p_name, local)
	var saved_vitals: Dictionary = saved.get("vitals", {})
	h.experience.xp = maxf(float(saved.get("xp", 0.0)), 0.0)
	if not saved.is_empty() and float(saved_vitals.get("health", 1.0)) > 0.0:
		h.teleport(saved["position"], float(saved.get("yaw", 0.0)))
		h.vitals.from_dict(saved_vitals)
		h.days = maxf(float(saved.get("days", 0.0)), 0.0)
		var horse: Dictionary = saved.get("horse", {})
		var horse_def := ContentRegistry.get_def("fauna", StringName(str(horse.get("fauna", "")))) as FaunaDef
		if horse_def != null and horse_def.rideable:
			h.mount_horse(horse_def, float(horse.get("scale", 1.0)), float(horse.get("health", -1.0)))
	else:
		var spot := human_spawn_point()
		h.teleport(spot["position"], spot["yaw"])
	_players_joined += 1
	var player := NetPlayer.new(peer, p_name, h)
	player.last_state = h.capture_state(id)
	player.last_server_tick = tick
	players[peer] = player
	print("[net] %s joined (peer %d, human %d)" % [p_name, peer, id])
	return player


## Creates a human player's body node (see `_make_dragon`).
func _make_human(id: int, def: HumanPlayerDef, owner: int, p_name: String, simulated: bool) -> HumanBody:
	var h := HumanBody.new(def, world)
	h.name = "Human%d" % id
	_add_body(id, h, owner, p_name, simulated)
	return h


## Where the n-th player to join appears: on land near the world centre,
## later players spread round a circle.
func _spawn_point(n: int) -> Vector3:
	if _land_spawn == Vector2.INF:
		_land_spawn = world.shape.find_land(Vector2.ZERO)
	var p := _land_spawn
	if n > 0:
		var angle := float(n) * 2.4
		p += Vector2(cos(angle), sin(angle)) * SPAWN_RING
	return Vector3(p.x, world.shape.spawn_height(p.x, p.y) + 1.0, p.y)


func _on_peer_disconnected(peer: int) -> void:
	var player: NetPlayer = players.get(peer)
	if player == null:
		return
	_remember_player(player)
	players.erase(peer)
	hunting.forget(peer)
	emotes.forget(peer)
	scents.forget(peer)
	combat.drop(player)
	entities.forget_peer(peer)
	fires.forget_peer(peer)
	patches.forget_peer(peer)
	fauna.forget_peer(peer)
	print("[net] %s left (peer %d)" % [player.player_name, peer])
	_remove_body(player.body.net_id)


## Puts a remote player's body somewhere else: the server copy at once,
## the client when the correction arrives.
func _correct(player: NetPlayer, state: DragonState) -> void:
	player.correction_seq += 1
	player.last_state = state
	player.air_climb = 0.0
	player.last_client_tick = -1
	player.last_server_tick = tick
	var b := player.body
	b.net_buffer.clear()
	b.net_buffer.push(float(tick), state)
	b.apply_state(state, 0.0)
	b.reset_physics_interpolation()
	correct.rpc_id(player.peer_id, player.correction_seq, state.pack())


## A player's dragon bites the terrain at `target` (server). Returns "" when
## dug, or why not.
## `boosted`: the ability key is held too (an ability with a dig boost
## digs bigger and faster bites, paid from the bar).
func try_dig(peer: int, target: Vector3, boosted: bool = false) -> String:
	var player: NetPlayer = players.get(peer)
	if player == null:
		return "no such player"
	var d := player.dragon
	var boost := AbilityRules.dig_boost(d.ability, boosted, d.vitals.energy.value)
	var reason := _dig_refusal(player, target, boost)
	if not reason.is_empty():
		player.refused_digs += 1
		player.last_dig_refusal = reason
		return reason
	var interval := DigRules.interval_ticks(d.def, settings.dig_power * boost, Engine.physics_ticks_per_second)
	player.dig_ready_tick = DigRules.next_ready_tick(tick, player.dig_ready_tick, interval)
	player.digs += 1
	var ratios := settings.effective()
	d.vitals.spend_stamina(d.def.dig_stamina, ratios)
	if boost > 1.0:
		player.boosted_digs += 1
		d.vitals.energy.add(-AbilityRules.dig_boost_cost(d.ability, d.def.dig_rate * settings.dig_power * boost, ratios.ability_cost))
	dig_at(DigRules.bite(d.def, d.chest(), target, boost))
	return ""


func _dig_refusal(player: NetPlayer, target: Vector3, boost: float = 1.0) -> String:
	var d := player.dragon
	if d.is_egg():
		return "an egg cannot dig"
	var interval := DigRules.interval_ticks(d.def, settings.dig_power * boost, Engine.physics_ticks_per_second)
	if not DigRules.in_reach(d.def, d.chest(), target, DigRules.REACH_SLACK):
		return "out of reach (%.1f m)" % d.chest().distance_to(target)
	if not DigRules.rate_ok(tick, player.dig_ready_tick, interval):
		return "too fast"
	if not d.vitals.can_spend_stamina(d.def.dig_stamina, settings.effective()):
		return "too tired"
	var op := DigRules.bite(d.def, d.chest(), target, boost)
	if not DigRules.above_floor(op):
		return "below the world floor"
	if not DigRules.has_ground(world.terrain_sdf(target), op.radius):
		return "nothing to dig"
	return ""


## Applies an op on the server and sends it to every client.
func dig_at(op: DigOp) -> void:
	if not is_server():
		return
	var index := world.edits.add(op, true)
	if config.mode != NetConfig.Mode.SINGLEPLAYER:
		terrain_edit.rpc(index, op.pack())


@rpc("any_peer", "call_remote", "reliable")
func request_dig(target: Vector3, boosted: bool) -> void:
	if is_server():
		try_dig(multiplayer.get_remote_sender_id(), target, boosted)


## Sends the whole edit log to a client that just joined, in chunks; live
## ops follow on the same ordered channel.
func _send_edit_log(peer: int) -> void:
	var ops := world.edits.edit_log
	for first in range(0, ops.size(), EDIT_LOG_CHUNK):
		edit_log.rpc_id(peer, first, ops.pack_range(first, first + EDIT_LOG_CHUNK))


@rpc("authority", "call_remote", "reliable")
func terrain_edit(index: int, bytes: PackedByteArray) -> void:
	var op := DigOp.unpack(bytes)
	if world == null or op == null:
		return  # not welcomed yet: the edit log sent after welcome has it
	_receive_ops(index, [op], true)


@rpc("authority", "call_remote", "reliable")
func edit_log(first: int, bytes: PackedByteArray) -> void:
	if world != null:
		_receive_ops(first, EditLog.unpack_all(bytes), false)


## Adds ops numbered from `first` that this client does not have yet.
func _receive_ops(first: int, ops: Array[DigOp], live: bool) -> void:
	var have := world.edits.edit_log.size()
	if first > have:
		push_error("Terrain edits %d..%d missing" % [have, first - 1])
		return
	for i in range(have - first, ops.size()):
		world.edits.add(ops[i], live)


@rpc("any_peer", "call_remote", "reliable")
func request_teleport(pos: Vector3) -> void:
	# Debug only, no permission check yet (see docs/design/networking.md).
	if is_server():
		teleport_player(multiplayer.get_remote_sender_id(), pos)


## Tells each client about the bodies near it (spawn / despawn) and sends
## their current states.
func _send_snapshots() -> void:
	var positions := {}
	var packed := {}
	for id: int in bodies:
		var b: PlayerBody = bodies[id]
		positions[id] = b.global_position
		packed[id] = b.capture_state(id).pack()
	for player: NetPlayer in players.values():
		if player.body.simulated:
			continue  # this machine's own player sees everything already
		var own := player.body.net_id
		var others := positions.duplicate()
		others.erase(own)
		var change := player.interest.update(positions[own], others)
		for id: int in change["leave"]:
			despawn_dragon.rpc_id(player.peer_id, id)
		for id: int in change["enter"]:
			_send_spawn(player.peer_id, bodies[id], packed[id])
		var bytes := PackedByteArray()
		for id: int in player.interest.visible:
			bytes.append_array(packed[id])
		snapshot.rpc_id(player.peer_id, tick, bytes)


## Tells client `peer` about a body it now sees, with its state `bytes`.
func _send_spawn(peer: int, b: PlayerBody, bytes: PackedByteArray) -> void:
	match b.body_kind():
		PlayerBody.KIND_DRAGON:
			var d := b as Dragon
			spawn_dragon.rpc_id(peer, d.net_id, d.owner_peer, d.player_name, String(d.def.id), String(d.stage.id), bytes)
			if not d.experience.upgrades.is_empty():
				dragon_ranks.rpc_id(peer, d.net_id, d.experience.upgrades)
			if d.is_hybrid():
				dragon_kind.rpc_id(peer, d.net_id, String(d.species.id), LineageRules.write(d.elements))
		PlayerBody.KIND_HUMAN:
			var h := b as HumanBody
			spawn_human.rpc_id(peer, h.net_id, h.owner_peer, h.player_name, String(h.def.id), bytes)
		_:
			push_error("No spawn message for a %s body" % b.body_kind())


@rpc("any_peer", "call_remote", "unreliable_ordered", CHANNEL_REPORT)
func report_move(client_tick: int, seq: int, bytes: PackedByteArray) -> void:
	if not is_server():
		return
	var player: NetPlayer = players.get(multiplayer.get_remote_sender_id())
	if player == null or player.body.simulated or seq != player.correction_seq:
		return  # unknown, or sent before the client saw our last correction
	var s := DragonState.unpack(bytes)
	if s == null or client_tick <= player.last_client_tick:
		return
	var b := player.body
	s.id = b.net_id
	# Whether it is dead is the server's call, not the client's copy.
	s.dead = b.vitals.dead
	# So is whether there is anything left in the bar to breathe with.
	s.breathing = s.breathing and not s.dead and not b.vitals.energy.is_empty()
	player.reports += 1
	var rate := float(Engine.physics_ticks_per_second)
	var server_ticks := tick - player.last_server_tick
	var client_ticks := client_tick - player.last_client_tick if player.last_client_tick >= 0 else server_ticks
	var seconds := MoveCheck.move_seconds(client_ticks, server_ticks, rate)
	var reason := ""
	var climb := MoveCheck.smooth_climb(player.air_climb, player.last_state, s, _climb_rate(player.last_state, s, seconds))
	# A storm's wind moves a flier on top of its own speed, and lifts it.
	var in_storm := _in_storm(player.last_state.position) or _in_storm(s.position)
	player.move_check.wind_slack = StormWind.max_speed(world.storm.def, settings.storm_wind) if in_storm else 0.0
	if tick <= player.push_slack_until:
		# A push (wing gust, tail sweep) moves it on top of its own speed.
		player.move_check.wind_slack += player.push_slack
	var lift := StormWind.max_updraft(world.storm.def, settings.storm_wind) if in_storm else 0.0
	if not player.move_check.move_ok(player.last_state.position, s.position, seconds):
		reason = "%.1f m in %.2f s" % [player.last_state.position.distance_to(s.position), seconds]
	elif MoveCheck.is_buried(world.terrain_sdf(b.buried_point(s.position))) and not b.may_be_inside(s):
		reason = "inside the ground"
	else:
		reason = b.move_refusal(_exhausted_seconds(player), player.last_state, s, climb - lift)
	if not reason.is_empty():
		player.rejected_moves += 1
		player.last_rejection = reason
		print("[net] rejected move of %s: %s" % [player.player_name, reason])
		var back := player.last_state.duplicate_state()
		back.velocity = Vector3.ZERO
		back.flapping = false
		_correct(player, back)
		return
	player.last_state = s
	player.air_climb = climb
	player.last_client_tick = client_tick
	player.last_server_tick = tick
	player.clock.observe(client_tick, tick)
	b.net_buffer.push(player.clock.to_local(client_tick), s)


## Whether world point `p` is under the storm now (its wind may blow there).
func _in_storm(p: Vector3) -> bool:
	return world.storm.strength_at(Vector2(p.x, p.z), world.clock.seconds) > 0.0


## Metres per second risen between two reported states.
static func _climb_rate(from: DragonState, to: DragonState, seconds: float) -> float:
	return (to.position.y - from.position.y) / maxf(seconds, 1.0 / Engine.physics_ticks_per_second)


## How long the server has known the player is out of stamina (-1 = not).
func _exhausted_seconds(player: NetPlayer) -> float:
	if player.exhausted_tick < 0:
		return -1.0
	return float(tick - player.exhausted_tick) / Engine.physics_ticks_per_second


func _refuse(peer: int, reason: String) -> void:
	print("[net] refused peer %d: %s" % [peer, reason])
	refused.rpc_id(peer, reason)
	get_tree().create_timer(REFUSE_GRACE).timeout.connect(func() -> void:
		if multiplayer.multiplayer_peer != null and peer in multiplayer.get_peers():
			multiplayer.multiplayer_peer.disconnect_peer(peer))


@rpc("any_peer", "call_remote", "reliable")
func hello(version: int, p_name: String, dragon_type: String, body_kind: String) -> void:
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
	if not [PlayerBody.KIND_DRAGON, PlayerBody.KIND_HUMAN].has(StringName(body_kind)):
		_refuse(peer, "Unknown body: %s" % body_kind)
		return
	var player := _add_player(peer, p_name.left(32), DragonDef.load_by_id(StringName(dragon_type)), StringName(body_kind))
	var b := player.body
	var d := player.dragon
	welcome.rpc_id(peer, world.world_seed, tick, world.clock.seconds, b.net_id, b.global_position, b.heading(),
			String(d.stage.id) if d != null else "", d.age_days if d != null else 0.0)
	if d != null and (d.species.id != StringName(dragon_type) or d.is_hybrid()):
		# It lives on as another species or a hybrid (Phase 31).
		dragon_kind.rpc_id(peer, d.net_id, String(d.species.id), LineageRules.write(d.elements))
	world_settings.rpc_id(peer, settings.to_dict())
	_send_edit_log(peer)
	nesting.send_all(peer)


# --- Client -----------------------------------------------------------------

## The game cannot go on; said once (Main goes back to the start menu).
func end(reason: String) -> void:
	if has_ended:
		return
	has_ended = true
	ended.emit(reason)


func _on_connection_failed() -> void:
	end("Could not reach %s:%d" % [config.address, config.port])


func _on_server_disconnected() -> void:
	end("The server closed the connection" if world != null else "The server at %s:%d closed the connection" % [config.address, config.port])


func _on_connect_timeout() -> void:
	if world == null and not has_ended and is_inside_tree():
		end("Could not reach %s:%d (no answer in %d s)" % [config.address, config.port, int(connect_timeout)])


func _on_connected() -> void:
	print("[net] connected as peer %d" % multiplayer.get_unique_id())
	hello.rpc_id(1, PROTOCOL_VERSION, config.player_name, String(config.dragon_type), String(config.body_kind))


@rpc("authority", "call_remote", "reliable")
func welcome(world_seed: int, server_tick: int, world_seconds: float, dragon_id: int, pos: Vector3, yaw: float, stage: String, age_days: float) -> void:
	if world != null:
		return
	print("[net] welcome: seed %d, dragon %d" % [world_seed, dragon_id])
	_server_clock.observe(server_tick, tick)
	_create_world(world_seed)
	world.clock.seconds = world_seconds
	# The time scale arrives with the first sync_time (within 10 s).
	if config.body_kind == PlayerBody.KIND_HUMAN:
		var h := _make_human(dragon_id, HumanPlayerDef.default_def(), multiplayer.get_unique_id(), config.player_name, true)
		h.teleport(pos, yaw)
		_set_local_body(h)
		return
	var d := _make_dragon(dragon_id, DragonDef.load_by_id(config.dragon_type), multiplayer.get_unique_id(), config.player_name, true,
			GrowthRules.by_id(StringName(stage)))
	d.age_days = age_days
	d.teleport(pos, yaw)
	_set_local_body(d)


@rpc("authority", "call_remote", "reliable")
func spawn_dragon(id: int, owner: int, p_name: String, dragon_type: String, stage: String, bytes: PackedByteArray) -> void:
	var s := DragonState.unpack(bytes)
	if world == null or bodies.has(id) or s == null:
		return
	var d := _make_dragon(id, DragonDef.load_by_id(StringName(dragon_type)), owner, p_name, false, GrowthRules.by_id(StringName(stage)))
	d.apply_state(s, 0.0)
	d.reset_physics_interpolation()


## Another player's human comes into view (`def_id`: its HumanPlayerDef).
@rpc("authority", "call_remote", "reliable")
func spawn_human(id: int, owner: int, p_name: String, def_id: String, bytes: PackedByteArray) -> void:
	var s := DragonState.unpack(bytes)
	if world == null or bodies.has(id) or s == null:
		return
	var def := HumanPlayerDef.by_id(StringName(def_id))
	var h := _make_human(id, def if def != null else HumanPlayerDef.default_def(), owner, p_name, false)
	# Its weapon and horse come with its states (the server's hand is the real one).
	h.shows_states = true
	h.apply_state(s, 0.0)
	h.reset_physics_interpolation()


## A dragon moved to another life stage (sent to every peer; one that does
## not see that dragon ignores it and gets the stage with `spawn_dragon`).
@rpc("authority", "call_remote", "reliable")
func dragon_stage(id: int, stage: String) -> void:
	var d: Dragon = dragons.get(id)
	var def := GrowthRules.by_id(StringName(stage))
	if d != null and def != null:
		d.set_stage(def)


## A player's dragon's upgrade ranks (sent to every peer and with
## `spawn_dragon`): others draw it at the size they give.
@rpc("authority", "call_remote", "reliable")
func dragon_ranks(id: int, ranks: Dictionary) -> void:
	var d: Dragon = dragons.get(id)
	if d != null and d.experience.upgrades != ranks:
		d.experience.upgrades = ranks.duplicate()
		d.regrow()


## A dragon's body species and elements (Phase 31; sent to every peer, and
## with `spawn_dragon` for a hybrid).
@rpc("authority", "call_remote", "reliable")
func dragon_kind(id: int, species: String, elements: Array) -> void:
	var d: Dragon = dragons.get(id)
	if d != null and DragonDef.exists(StringName(species)):
		var def := DragonDef.load_by_id(StringName(species))
		d.set_kind(def, LineageRules.read(elements, def.element_id()))


## Asks the server to send `emote` to the dragon `target` (host: at once).
func request_emote(emote: StringName, target: int) -> void:
	if is_server():
		emotes.receive(multiplayer.get_unique_id(), emote, target)
	elif _is_connected():
		emote_request.rpc_id(1, String(emote), target)


@rpc("any_peer", "call_remote", "reliable")
func emote_request(emote: String, target: int) -> void:
	if is_server():
		emotes.receive(multiplayer.get_remote_sender_id(), StringName(emote), target)


## Server: tells `peer` the net ids of its family dragons (the host keeps its own).
func send_family(peer: int, ids: PackedInt32Array) -> void:
	if peer == multiplayer.get_unique_id():
		family_ids(ids)
	else:
		family_ids.rpc_id(peer, ids)


## The server's word on this player's family dragons (the emote menu).
@rpc("authority", "call_remote", "reliable")
func family_ids(ids: PackedInt32Array) -> void:
	emotes.family = ids


## Server: tells `peer` what its dragon smells (ScentService.pack).
func send_scents(peer: int, packed: PackedInt32Array) -> void:
	if peer == multiplayer.get_unique_id():
		scents_smelled(packed)
	else:
		scents_smelled.rpc_id(peer, packed)


## The server's word on the dragons this player smells (the compass).
@rpc("authority", "call_remote", "reliable")
func scents_smelled(packed: PackedInt32Array) -> void:
	scents.receive(packed)


## Server: `peer` sees `emote` over the head of dragon `id`.
func send_emote_shown(peer: int, id: int, emote: StringName) -> void:
	if peer == multiplayer.get_unique_id():
		emote_shown(id, String(emote))
	else:
		emote_shown.rpc_id(peer, id, String(emote))


@rpc("authority", "call_remote", "reliable")
func emote_shown(id: int, emote: String) -> void:
	emotes.shown(id, StringName(emote))


## The server's word on the local dragon's age (days).
@rpc("authority", "call_remote", "reliable")
func player_age(days: float) -> void:
	if local_dragon != null:
		local_dragon.age_days = days


@rpc("authority", "call_remote", "reliable")
func despawn_dragon(id: int) -> void:
	var b: PlayerBody = bodies.get(id)
	if b != null and not b.simulated:
		_remove_body(id)


@rpc("authority", "call_remote", "unreliable_ordered", CHANNEL_SNAPSHOT)
func snapshot(server_tick: int, bytes: PackedByteArray) -> void:
	if world == null:
		return
	_server_clock.observe(server_tick, tick)
	var t := _server_clock.to_local(server_tick)
	for s in DragonState.unpack_all(bytes):
		var b: PlayerBody = bodies.get(s.id)
		if b != null and not b.simulated:
			b.net_buffer.push(t, s)


@rpc("authority", "call_remote", "reliable")
func sync_time(seconds: float, time_scale: float, weather: Dictionary, storm: Dictionary) -> void:
	if world != null:
		world.clock.seconds = seconds
		world.clock.time_scale = time_scale
		if weather != world.weather.to_dict():
			world.weather.from_dict(weather)
		if storm != world.storm.to_dict():
			world.storm.from_dict(storm)


@rpc("authority", "call_remote", "reliable")
func refused(reason: String) -> void:
	end("The server refused to let you in: %s" % reason)


@rpc("authority", "call_remote", "reliable")
func correct(seq: int, bytes: PackedByteArray) -> void:
	var s := DragonState.unpack(bytes)
	if local_body == null or s == null:
		return
	_correction_seq = seq
	local_body.apply_correction(s)

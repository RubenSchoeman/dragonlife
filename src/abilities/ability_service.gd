class_name AbilityService
extends Node
## Dragon abilities (the ability key, `Q`), at /root/Main/Session/Abilities
## on every machine. A held breath is a flag on the dragon (DragonState
## FLAG_BREATH, its owner decides it from its own copy of the bar, the
## server re-checks it); the server spends the bar. A projectile is asked
## for on the press; the server shoots it, flies it and tells clients the
## launch, which they replay for the picture. Effects on what is hit are
## Phase 7 task 3. See docs/design/abilities.md.

var session: Session
## Every machine: shots in flight, id -> Projectile.
var projectiles := {}
## Server: where the last shot came down (for tests), and how many have.
var last_landing := Vector3.INF
var landings := 0
## Null on a machine without a screen.
var view: AbilityView
var _next_projectile := 1
var _world: World


func _init(p_session: Session = null) -> void:
	session = p_session


## Called by the Session once the world exists.
func start(world: World) -> void:
	_world = world
	if World.has_visuals():
		view = AbilityView.new(session, self)
		view.name = "AbilityView"
		world.add_child(view)


## Every physics tick, after the dragons moved (all machines).
func tick() -> void:
	var dt := 1.0 / Engine.physics_ticks_per_second
	var d := session.local_dragon
	if d != null and d.ability_pressed and d.ability != null and not d.ability.is_breath():
		if session.is_server():
			shoot(session.multiplayer.get_unique_id())
		elif _connected():
			request_shoot.rpc_id(1)
	if session.is_server():
		var ratio := session.settings.effective().ability_cost
		for player: NetPlayer in session.players.values():
			_breathe(player, ratio, dt)
	_fly(dt)


# --- Server -------------------------------------------------------------------

## One tick of a held breath: spends the bar (server).
func _breathe(player: NetPlayer, ratio: float, dt: float) -> void:
	var d := player.dragon
	var ab := d.ability
	if ab == null or not ab.is_breath() or not d.breathing or d.vitals.dead or d.vitals.energy.is_empty():
		return
	d.vitals.energy.add(-AbilityRules.breath_cost(ab, dt, ratio))
	player.breath_seconds += dt


## A player's dragon shoots its projectile ability (server). Returns what
## happened, for tests.
func shoot(peer: int) -> String:
	var player: NetPlayer = session.players.get(peer)
	if player == null:
		return "no such player"
	var d := player.dragon
	var ab := d.ability
	var ratio := session.settings.effective().ability_cost
	var result := ""
	if d.vitals.dead:
		result = "dead"
	elif ab == null or ab.is_breath():
		result = "no projectile ability"
	elif session.tick < player.ability_ready_tick:
		result = "too fast"
	elif not AbilityRules.can_shoot(ab, d.vitals.energy.value, ratio):
		result = "no energy"
	else:
		player.ability_ready_tick = session.tick + AbilityRules.cooldown_ticks(ab, Engine.physics_ticks_per_second)
		d.vitals.energy.add(-ab.energy_per_use * ratio)
		player.shots += 1
		var origin := AbilityRules.mouth(d.def, d.global_position, d.motion.yaw)
		var dir := AbilityRules.aim(d.motion.yaw, d.input.look_yaw, d.input.look_pitch)
		var p := _launch(_next_projectile, ab, d.net_id, origin, AbilityRules.launch_velocity(ab, dir, d.motion.velocity))
		_next_projectile += 1
		if session.config.mode != NetConfig.Mode.SINGLEPLAYER:
			projectile_fired.rpc(p.id, String(ab.id), d.net_id, p.position, p.velocity)
		result = "shot"
	player.last_shot = result
	return result


# --- Any machine --------------------------------------------------------------

func _launch(id: int, ab: AbilityDef, owner_id: int, pos: Vector3, vel: Vector3) -> Projectile:
	var p := Projectile.new()
	p.id = id
	p.ability = ab
	p.owner_id = owner_id
	p.position = pos
	p.velocity = vel
	projectiles[id] = p
	return p


## Moves every shot one tick; a shot that reaches the ground lands there.
func _fly(dt: float) -> void:
	if projectiles.is_empty() or _world == null:
		return
	var sdf := _world.terrain_sdf
	for p: Projectile in projectiles.values():
		var step := AbilityRules.projectile_step(p.ability, p.position, p.velocity, dt)
		p.age += dt
		if float(sdf.call(step[0])) < 0.0:
			p.position = AbilityRules.landing_point(p.position, step[0], sdf)
			p.landed = true
			p.done = true
			if session.is_server():
				last_landing = p.position
				landings += 1
		else:
			p.position = step[0]
			p.velocity = step[1]
			p.done = p.age >= p.ability.max_flight
	for id: int in projectiles.keys():
		var p: Projectile = projectiles[id]
		if p.done:
			if view != null:
				view.projectile_ended(p)
			projectiles.erase(id)


func _connected() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


@rpc("any_peer", "call_remote", "reliable")
func request_shoot() -> void:
	if session.is_server():
		shoot(multiplayer.get_remote_sender_id())


## Client: the server shot a projectile; fly the same arc for the picture.
@rpc("authority", "call_remote", "reliable")
func projectile_fired(id: int, ability_id: String, owner_id: int, pos: Vector3, vel: Vector3) -> void:
	var ab := AbilityDef.load_by_id(StringName(ability_id))
	if ab != null:
		_launch(id, ab, owner_id, pos, vel)

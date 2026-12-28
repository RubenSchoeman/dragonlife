class_name RideService
extends Node
## Human players on horses, at /root/Main/Session/Rides on every machine.
## The local human body notes a press of the use key (HumanBody.ride_pressed);
## the server gets it on or off a horse at once, a client asks by RPC. While
## ridden, a horse is no fauna creature: the body carries it (HumanBody.horse)
## until its rider gets off (it is put back, tame), dies (the same) or the
## horse dies (a corpse; the rider is thrown). The owner learns its mount by
## `mounted`. See docs/design/human_player.md ("Part D").

var session: Session
## Server: what happened last (tests and the console).
var last_result := ""
## Server: riders thrown (tests).
var thrown := 0

## Server: what each owner was last told (net id -> "kind:health").
var _told := {}


func _init(p_session: Session = null) -> void:
	session = p_session


## Every physics tick (all machines): the local human's use key; on the
## server, every human player's horse.
func tick() -> void:
	var h := session.local_body as HumanBody
	if h != null and h.ride_pressed:
		h.ride_pressed = false
		if session.is_server():
			use(session.multiplayer.get_unique_id())
		elif _connected():
			request_ride.rpc_id(1)
	if session.is_server():
		for player: NetPlayer in session.players.values():
			var b := player.body as HumanBody
			if b != null:
				_watch(player, b)


## The use key of `peer`'s human (server): off the horse it rides, else on
## the nearest tame horse in reach. Returns what happened.
func use(peer: int) -> String:
	var player: NetPlayer = session.players.get(peer)
	var h := player.body as HumanBody if player != null else null
	if h == null:
		last_result = "not a human"
	elif h.vitals.dead:
		last_result = "dead"
	elif h.is_mounted():
		last_result = dismount(player)
	else:
		last_result = mount_nearest(player)
	return last_result


## Gets `player`'s human on the nearest tame horse in reach (server).
func mount_nearest(player: NetPlayer) -> String:
	var h := player.body as HumanBody
	if h.motion.mode == DragonMode.SWIM:
		return "swimming"
	var sim := session.fauna.sim
	if sim == null:
		return "no animals"
	var c := RideRules.nearest(sim.creatures.values(), h.global_position)
	if c == null:
		return "no tame horse near"
	return mount(player, c)


## Gets `player`'s human on horse `c` (server): the horse leaves the
## animals (and its castle's stable for good) and becomes part of the body.
func mount(player: NetPlayer, c: Creature) -> String:
	var h := player.body as HumanBody
	var fauna := session.fauna
	if c.castle != &"" and fauna.garrisons != null:
		fauna.garrisons.take(c)
	fauna.remove(c.id)
	h.mount_horse(c.def, c.scale, c.health)
	# Up in the saddle where the horse stood, facing its way.
	var ground := session.combat.ground_below(Vector3(h.global_position.x, h.global_position.y + 1.0, h.global_position.z))
	h.motion.yaw = c.yaw
	h.rotation.y = c.yaw
	h.global_position.y = maxf(h.global_position.y, ground.y)
	_tell(player, h)
	print("[ride] %s got on a %s" % [player.player_name, c.def.id])
	return "got on a %s" % c.def.id


## Gets `player`'s human off its horse (server): the horse stands where it
## is, tame (`wild`: thrown, it bolts). Returns what happened.
func dismount(player: NetPlayer, wild: bool = false) -> String:
	var h := player.body as HumanBody
	if not h.is_mounted():
		return "not riding"
	var c := _put_back(h)
	if c != null and wild:
		# Thrown off: the horse is no longer tame and bolts.
		c.tame = false
		MountRules.go_wild(c, session.fauna.sim.new_group())
	h.dismount_horse()
	# Down beside it, on its left.
	var side := Vector3(-cos(h.motion.yaw), 0.0, sin(h.motion.yaw)) * RideRules.RADIUS * 2.0
	var at := session.combat.ground_below(h.global_position + side + Vector3.UP * 2.0)
	h.teleport(at + Vector3.UP * 0.1, h.motion.yaw)
	session.teleport_player(player.peer_id, h.global_position)
	_tell(player, h)
	print("[ride] %s got off" % player.player_name)
	return "got off the %s" % (c.def.id if c != null else &"horse")


## A wing gust throws the rider off (server; docs/design/wing_gust.md): the
## horse goes back among the animals wild and bolts, the rider lands beside
## it hurt by the fall (RideRules.throw_damage at the riding speed).
## Returns whether it was riding.
func unhorse(player: NetPlayer) -> bool:
	var h := player.body as HumanBody
	if h == null or not h.is_mounted():
		return false
	var speed := h.motion.horizontal_speed()
	dismount(player, true)
	var loss := RideRules.throw_damage(h.def, speed)
	if loss > 0.0:
		h.vitals.damage(loss, session.settings.effective())
	thrown += 1
	session.nesting.tell(player.peer_id, PackedStringArray(["A dragon's wings blow you off your horse."]), true)
	return true


## The horse of `h` back among the animals where the body stands: tame, its
## own group, its health as it was. Returns it.
func _put_back(h: HumanBody) -> Creature:
	var fauna := session.fauna
	if fauna.sim == null or h.horse == null:
		return null
	var c := fauna.spawn(h.horse, h.horse_scale, h.global_position, fauna.sim.new_group(), h.motion.yaw)
	c.tame = true
	c.health = clampf(h.horse_health, 0.1, h.horse_max())
	return c


## A hit on a mounted human: the horse's share (server). Kills the horse
## (`killer`: a dragon's net id as a negative number, or 0) and throws the rider.
func hurt_horse(player: NetPlayer, amount: float, killer: int = 0) -> void:
	var h := player.body as HumanBody
	if h == null or not h.is_mounted() or amount <= 0.0:
		return
	h.horse_health -= amount
	if h.horse_health <= 0.0:
		throw(player, killer)


## The horse dies under its rider (server): a corpse where it fell (XP to
## its killer as for any animal), the rider on the ground, hurt by the fall.
func throw(player: NetPlayer, killer: int = 0) -> void:
	var h := player.body as HumanBody
	var fauna := session.fauna
	var c := _put_back(h)
	var speed := h.motion.horizontal_speed()
	h.dismount_horse()
	if c != null:
		# Dies as an animal does: corpse, cry, the killer's XP.
		fauna.damage(c.id, c.health + 1000.0, killer)
	var loss := RideRules.throw_damage(h.def, speed)
	if loss > 0.0:
		h.vitals.damage(loss, session.settings.effective())
	thrown += 1
	_tell(player, h)
	session.nesting.tell(player.peer_id, PackedStringArray(["Your horse is dead: you are thrown off."]), true)
	print("[ride] %s thrown (%.0f m/s, lost %.0f health)" % [player.player_name, speed, loss])


## Server, every tick: a dead rider's horse goes back to the animals; a
## horse in deep water puts its rider off; a changed mount is told.
func _watch(player: NetPlayer, h: HumanBody) -> void:
	if h.is_mounted():
		if h.vitals.dead:
			_put_back(h)
			h.dismount_horse()
		elif h.submersion() > RideRules.wade_depth(h.horse, h.horse_scale) + 0.3:
			dismount(player)
	if session.tick % 15 == 0 or not _told.has(h.net_id):
		_tell(player, h)


## Tells the owner what it rides, when that changed (server).
func _tell(player: NetPlayer, h: HumanBody) -> void:
	var key := "%d:%d" % [RideRules.kind_index(h.horse), roundi(h.horse_health)]
	if _told.get(h.net_id, "") == key:
		return
	_told[h.net_id] = key
	if not h.simulated and _connected():
		mounted.rpc_id(player.peer_id, RideRules.kind_index(h.horse), h.horse_scale, h.horse_health)


func _connected() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


@rpc("any_peer", "call_remote", "reliable")
func request_ride() -> void:
	if session.is_server():
		use(multiplayer.get_remote_sender_id())


## The owner's own body: what it rides (kind 0: on foot) and the horse's health.
@rpc("authority", "call_remote", "reliable")
func mounted(kind: int, horse_scale: float, health: float) -> void:
	var h := session.local_body as HumanBody
	if h == null:
		return
	var def := RideRules.kind_of(kind)
	if def == null:
		if h.is_mounted():
			h.dismount_horse()
		return
	if h.horse != def:
		h.mount_horse(def, horse_scale, health)
	h.horse_health = health

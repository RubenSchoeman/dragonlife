class_name WeaponService
extends Node
## A human player's weapons, at /root/Main/Session/Weapons on every
## machine. The local human body queues its attack, block and switch
## intents (HumanBody.weapon_intents); the server applies them to its hand
## of that player and decides every hit; a client also runs them on its own
## hand (the picture) and sends them on. See docs/design/human_player.md
## ("Part C").

## Humans of the player's castle, catapults and stable horses are friends.
var session: Session
## Server: counters for tests and the console.
var swings := 0
var shots := 0
var melee_hits := 0
var last_result := ""


func _init(p_session: Session = null) -> void:
	session = p_session


## Lance strikes (tests).
var lance_hits := 0


## Every physics tick (all machines): sends on the local human's intents;
## on the server, every couched lance.
func tick() -> void:
	if session.is_server():
		for player: NetPlayer in session.players.values():
			var rider := player.body as HumanBody
			if rider != null and rider.hand.couched and rider.is_mounted() and not rider.vitals.dead:
				_lance(rider)
	var h := session.local_body as HumanBody
	if h == null or h.weapon_intents.is_empty():
		return
	var intents := h.weapon_intents.duplicate()
	h.weapon_intents.clear()
	var server := session.is_server()
	for intent: Dictionary in intents:
		if server:
			apply(session.multiplayer.get_unique_id(), intent)
			continue
		_run_on(h, intent, HumanBody.clock())
		if _connected():
			request_weapon.rpc_id(1, String(intent["do"]), bool(intent.get("on", false)), int(intent.get("index", 0)))


## Applies an intent of `peer`'s human (server). Returns what happened.
func apply(peer: int, intent: Dictionary) -> String:
	var player: NetPlayer = session.players.get(peer)
	if player == null:
		return "no such player"
	var h := player.body as HumanBody
	if h == null:
		return "not a human"
	if h.vitals.dead:
		return "dead"
	if player.effects.is_down() and intent.get("do", "") != "release" and not (intent.get("do", "") == "block" and not intent.get("on", false)):
		last_result = "knocked down"
		return last_result
	var result := _run_on(h, intent, HumanBody.clock())
	var act := String(result.get("act", ""))
	var text := String(result.get("why", act))
	var w := h.hand.weapon()
	if act == "swing" or act == "shoot":
		var ratios := session.settings.effective()
		if h.motion.mode == DragonMode.SWIM:
			text = "swimming"
		elif not h.vitals.can_spend_stamina(w.stamina, ratios):
			text = "too tired"
		else:
			h.vitals.spend_stamina(w.stamina, ratios)
			text = _swing(player, h, w, ratios) if act == "swing" else _shoot(h, w, float(result.get("power", 1.0)))
	last_result = text
	return text


## Runs an intent on a hand at `now`: {"act", "power"} or {"why"}.
func _run_on(h: HumanBody, intent: Dictionary, now: float) -> Dictionary:
	match String(intent.get("do", "")):
		"press":
			return h.hand.press(now)
		"release":
			return h.hand.release(now)
		"block":
			return {"act": "block" if h.hand.set_block(bool(intent.get("on", false)), now) else "guard down"}
		"switch":
			h.hand.switch(int(intent.get("index", 0)), now)
			return {"act": "took up %s" % h.hand.weapon_id()}
	return {"why": "unknown"}


## Takes up weapon `p_id` (server or the local body; the console).
func switch_to(h: HumanBody, p_id: StringName) -> bool:
	var i := h.hand.find(p_id)
	if i < 0:
		return false
	h.weapon_intents.append({"do": "switch", "index": i})
	return true


## A melee blow (server): every animal and dragon in reach and arc but
## its friends. Returns what happened.
func _swing(player: NetPlayer, h: HumanBody, w: WeaponDef, ratios: WorldSettings) -> String:
	swings += 1
	var chest := h.chest()
	var yaw := h.motion.yaw
	var slack := 0.0 if h.simulated else CombatRules.REMOTE_SLACK
	if h.is_mounted():
		# Down from the saddle it reaches farther.
		slack += MountRules.REACH
	var hits := PackedStringArray()
	var fauna := session.fauna
	if fauna.sim != null:
		for c: Creature in fauna.sim.creatures.values():
			if c.state == Creature.State.HELD or is_friend(c):
				continue
			if not WeaponRules.melee_hits(w, chest, yaw, CombatRules.centre(c), CombatRules.radius(c), slack):
				continue
			var killed := fauna.damage(c.id, w.damage * ratios.damage_dealt, -h.net_id, false, h.global_position)
			hits.append("%s %s" % ["killed" if killed else "hit", c.def.id])
	for d in session.combat.body_targets(h):
		if not WeaponRules.melee_hits(w, chest, yaw, CombatRules.dragon_centre(d.def, d.global_position), CombatRules.dragon_radius(d.def), slack):
			continue
		if session.combat.hurt_by(d, w.damage, h) > 0.0:
			hits.append("%s %s" % ["killed" if d.vitals.dead else "hit", d.player_name])
	melee_hits += hits.size()
	session.cue(&"claw_swipe", chest, 0.5, 0.3)
	return "swung %s: %s" % [w.id, "missed" if hits.is_empty() else ", ".join(hits)]


## A couched lance (server, every tick): at a gallop the first animal or
## dragon its tip meets is struck once, and it comes up.
func _lance(h: HumanBody) -> void:
	var w := h.hand.weapon()
	var speed := h.motion.horizontal_speed()
	var dmg := RideRules.lance_damage(w, speed, h.horse.run_speed)
	if dmg <= 0.0:
		return
	var chest := h.chest()
	var yaw := h.motion.yaw
	var slack := 0.0 if h.simulated else CombatRules.REMOTE_SLACK
	var ratios := session.settings.effective()
	var hit := ""
	var fauna := session.fauna
	if fauna.sim != null:
		for c: Creature in fauna.sim.creatures.values():
			if c.state == Creature.State.HELD or is_friend(c):
				continue
			if WeaponRules.melee_hits(w, chest, yaw, CombatRules.centre(c), CombatRules.radius(c), slack):
				var killed := fauna.damage(c.id, dmg * ratios.damage_dealt, -h.net_id, false, h.global_position)
				hit = "%s %s" % ["killed" if killed else "hit", c.def.id]
				break
	if hit == "":
		for d in session.combat.body_targets(h):
			if WeaponRules.melee_hits(w, chest, yaw, CombatRules.dragon_centre(d.def, d.global_position), CombatRules.dragon_radius(d.def), slack):
				if session.combat.hurt_by(d, dmg, h) > 0.0:
					hit = "%s %s" % ["killed" if d.vitals.dead else "hit", d.player_name]
				break
	if hit == "":
		return
	h.hand.lance_struck(HumanBody.clock())
	lance_hits += 1
	session.cue(&"claw_swipe", chest, 0.8, 0.25)
	last_result = "lance at %.0f m/s (%.0f): %s" % [speed, dmg, hit]


## A shot (server): the weapon's missile along the look.
func _shoot(h: HumanBody, w: WeaponDef, power: float) -> String:
	var ab := w.missile_def()
	if ab == null:
		return "no missile"
	shots += 1
	var vel := WeaponRules.shot_velocity(w, h.input.look_yaw, h.input.look_pitch, power)
	session.abilities.fire_from(ab, h.shot_origin(), vel, 0, h.net_id, w.damage * WeaponRules.draw_power(power))
	return "shot %s (%.0f %%)" % [w.missile, power * 100.0]


## A creature a human player's blows and shots leave alone: a castle's
## people, its catapults and its stable horses.
static func is_friend(c: Creature) -> bool:
	return c.castle != &"" or c.tame or c.def is HumanDef or c.def is SiegeDef


func _connected() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


@rpc("any_peer", "call_remote", "reliable")
func request_weapon(what: String, on: bool, index: int) -> void:
	if session.is_server():
		apply(multiplayer.get_remote_sender_id(), {"do": what, "on": on, "index": index})

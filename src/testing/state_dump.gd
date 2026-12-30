class_name StateDump
extends RefCounted
## The live-game bridge's `state` answer as plain JSON data
## (docs/design/test_bridge.md): the player's body, its vitals, cooldowns,
## the clock and what is near. The pieces take plain objects (Vitals,
## DragonMotion, WorldClock...) so they are unit-tested without a scene
## tree; `of_session` gathers them from a running game.

const COOLDOWN_NAMES: Array[String] = ["bite", "claw", "ability", "tail", "gust"]


## A vector as [x, y, z], rounded to the centimetre (short JSON).
static func vec(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


static func vitals(v: Vitals) -> Dictionary:
	if v == null:
		return {}
	var out := {"dead": v.dead, "asleep": v.asleep, "exhausted": v.exhausted}
	for stat_name in ["health", "food", "water", "stamina", "energy"]:
		var s := v.stat(stat_name)
		if s != null:
			out[stat_name] = [snappedf(s.value, 0.1), snappedf(s.max_value, 0.1)]
	if v.dead:
		out["respawn_in"] = snappedf(v.respawn_in, 0.1)
	return out


## Seconds left on each attack slot (only the ones cooling down).
static func cooldowns(c: ActionCooldowns) -> Dictionary:
	var out := {}
	if c == null:
		return out
	for slot in ActionCooldowns.COUNT:
		var left := c.left(slot)
		if left > 0.0:
			out[COOLDOWN_NAMES[slot]] = snappedf(left, 0.01)
	return out


## How a dragon moves: mode name, flags, velocity and heading.
static func motion(m: DragonMotion) -> Dictionary:
	if m == null:
		return {}
	return {
		"mode": DragonMode.NAMES[m.mode] if m.mode >= 0 and m.mode < DragonMode.NAMES.size() else str(m.mode),
		"vel": vec(m.velocity),
		"speed": snappedf(m.horizontal_speed(), 0.01),
		"yaw": snappedf(m.yaw, 0.001),
		"flapping": m.flapping,
		"mantling": m.mantling(),
	}


static func clock(c: WorldClock) -> Dictionary:
	if c == null:
		return {}
	return {"day": c.day(), "hour": snappedf(c.hour(), 0.01), "seconds": snappedf(c.seconds, 0.01),
			"night": c.is_night(), "speed": c.speed}


## The entries (each with a "pos" Vector3) within `radius` of `centre`,
## nearest first, with "dist" added and "pos" made JSON. At most `limit`.
static func nearby(centre: Vector3, radius: float, entries: Array[Dictionary], limit: int = 40) -> Array[Dictionary]:
	var near: Array[Dictionary] = []
	for e in entries:
		var p: Vector3 = e["pos"]
		var d := p.distance_to(centre)
		if d <= radius:
			var copy := e.duplicate()
			copy["dist"] = snappedf(d, 0.01)
			near.append(copy)
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["dist"] < b["dist"])
	if near.size() > limit:
		near.resize(limit)
	for e in near:
		e["pos"] = vec(e["pos"])
	return near


## A player body: a dragon gets its motion, stage and cooldowns too.
static func body(b: PlayerBody) -> Dictionary:
	if b == null:
		return {}
	var out := {
		"kind": str(b.body_kind()),
		"net_id": b.net_id,
		"pos": vec(b.global_position) if b.is_inside_tree() else vec(b.position),
		"heading": snappedf(b.heading(), 0.001),
		"dead": b.is_dead(),
		"xp": snappedf(b.experience.xp, 0.1),
		"level": b.experience.level(),
	}
	out["type"] = type_of(b)
	var d := b as Dragon
	if d == null:
		return out
	out["stage"] = str(d.stage.id) if d.stage != null else ""
	out["age_days"] = snappedf(d.age_days, 0.01)
	out["ability"] = str(d.ability.id) if d.ability != null else ""
	out["grounded"] = d.is_inside_tree() and d.is_grounded()
	out["climbing"] = d.motion != null and d.motion.mode == DragonMode.CLING
	out["flying"] = d.motion != null and d.motion.mode == DragonMode.AIR
	out["swimming"] = d.motion != null and d.motion.mode == DragonMode.SWIM
	out["resting"] = d.is_resting()
	out["asleep"] = d.is_asleep()
	out["digging"] = d.digging
	out["eating"] = d.eating
	out["motion"] = motion(d.motion)
	out["cooldowns"] = cooldowns(d.cooldowns)
	return out


## The whole `state` answer for a running game (null session = no game).
static func of_session(session: Session, radius: float) -> Dictionary:
	var out := {"physics_frame": Engine.get_physics_frames(), "paused": false}
	if session == null:
		out["game"] = false
		return out
	out["game"] = true
	out["paused"] = session.get_tree() != null and session.get_tree().paused
	out["tick"] = session.tick
	out["server"] = session.is_server()
	if session.world != null:
		out["clock"] = clock(session.world.clock)
	if session.config != null:
		out["role"] = session.config.mode_name()
	out["players"] = players(session)
	var player := session.local_body
	out["player"] = body(player)
	out["vitals"] = vitals(session.local_vitals()) if player != null else {}
	if player != null:
		out["nearby"] = nearby(player.global_position, radius, entities(session, player))
	return out


## Every player's body this machine knows (not NPC dragons), by net id:
## {id, name, kind, type, pos, dead}. On a dedicated server these are all
## the players; on a client, the ones near it.
static func players(session: Session) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ids := session.bodies.keys()
	ids.sort()
	for net_id: int in ids:
		var b: PlayerBody = session.bodies[net_id]
		if session.npcs.has(net_id) or not is_instance_valid(b):
			continue
		out.append({"id": net_id, "name": b.player_name, "kind": str(b.body_kind()), "type": type_of(b),
				"pos": vec(b.global_position) if b.is_inside_tree() else vec(b.position), "dead": b.is_dead()})
	return out


## The body's content id (dragon type, human kind); "" when it has none.
static func type_of(b: PlayerBody) -> String:
	var def: Variant = b.get("def")
	return str(def.id) if def is BodyDef else ""


## Every other body, NPC dragon and animal this machine knows, as entries
## for `nearby`.
static func entities(session: Session, except: Node) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for net_id in session.bodies:
		var b: PlayerBody = session.bodies[net_id]
		if b == except or not is_instance_valid(b) or not b.is_inside_tree():
			continue
		var npc: NpcDragon = session.npcs.get(net_id)
		out.append({"kind": "npc_dragon" if npc != null else str(b.body_kind()), "id": net_id,
				"type": type_of(b),
				"name": b.player_name, "pos": b.global_position, "dead": b.is_dead()})
	if session.fauna != null and session.fauna.sim != null:
		for cid in session.fauna.sim.creatures:
			var c: Creature = session.fauna.sim.creatures[cid]
			out.append({"kind": "animal", "id": cid, "type": str(c.def.id) if c.def != null else "",
					"state": Creature.STATE_NAMES[c.state], "health": snappedf(c.health, 0.01), "pos": c.position})
	return out

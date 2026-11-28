class_name PatchService
extends Node
## Ground patches (frost, ice, mud, …), at /root/Main/Session/Patches on
## every machine. The server lays them where an ability meets land or water
## (AbilityService) and keeps the PatchField; four times a second whatever
## is in one is slowed, hurt or set burning (animals, NPC dragons, the feet
## of players' dragons, human players). Clients get the patches near them
## when they change and keep a copy (`World.patches`), so the machine that
## moves a dragon slows it itself and stands it on ice (PatchIce). Not
## saved. See docs/design/kin.md, "Part b".

## A body this tall is hidden in a hiding patch (steam) when its middle
## is (m over its feet).
const HIDE_MIDDLE := 1.0
## Physics ticks between steps and effect passes (4 a second at 60).
const STEP_EVERY := 15
## Physics ticks between sends to clients (when the patches changed), and
## between full resends (a player who moved into range).
const SEND_EVERY := 30
const RESEND_EVERY := 300
## Patches within this of a player are sent (m).
const SEND_RANGE := 800.0
## Seconds a patch's slow lasts on an animal or NPC dragon after a pass
## (a little over a pass, so it does not flicker).
const SLOW_HOLD := 0.4
## Ray step when looking for where an ability meets land or water (m).
const RAY_STEP := 1.0
## A shot that hits something in the air lays its patch on the ground under
## it when that is no further down than this (m).
const SHOT_DROP := 4.0

var session: Session
## Every machine: the patches (the server's, or a client's copy).
var field: PatchField
## Null on a machine without a screen.
var view: PatchView
## Every machine: colliders under the ice near the simulated bodies.
var ice: PatchIce
var _world: World
var _view_version := -1
## Server: peer -> field version it was last sent.
var _sent := {}


func _init(p_session: Session = null) -> void:
	session = p_session


## Called by the Session once the world exists (after the fires).
func start(world: World) -> void:
	_world = world
	field = PatchField.new()
	world.patches = field
	if session.is_server() and session.fires.field != null:
		session.fires.field.blocked = field.blocks_fire
	ice = PatchIce.new(field)
	ice.name = "PatchIce"
	world.add_child(ice)
	if World.has_visuals():
		view = PatchView.new(session)
		view.name = "PatchView"
		world.add_child(view)


## Every physics tick (all machines), after the abilities and fires.
func tick() -> void:
	if field == null:
		return
	var t := session.tick
	if t % STEP_EVERY == 0:
		var now := session.server_seconds()
		field.step(now)
		if session.is_server() and not field.patches.is_empty():
			_pass(now, float(STEP_EVERY) / Engine.physics_ticks_per_second)
	ice.update(_simulated_feet(), t)
	if view != null and field.version != _view_version:
		_view_version = field.version
		view.set_state(field, session.server_seconds())
	if session.is_server() and t % SEND_EVERY == 0:
		_send(t % RESEND_EVERY == 0)


# --- Server -------------------------------------------------------------------

## Whether a body standing at `feet` is hidden from animals (in steam).
func hides(feet: Vector3) -> bool:
	return field != null and not field.patches.is_empty() and field.hides_at(feet + Vector3.UP * HIDE_MIDDLE, 0.5)


## Lays `def` with its foot at `at` (server): `water` on the water surface;
## `by` the dragon laying it. A patch that douses puts out the fires there.
func lay(def: PatchDef, at: Vector3, water := false, by := 0) -> PatchSpot:
	if field == null or def == null:
		return null
	var s := field.lay(def, at, session.server_seconds(), water, by)
	if def.douses and session.fires.douse(at, def.radius) > 0:
		_count("fires_doused")
	if def.lights > 0.0 and not water:
		var lit := session.fires.light_round(at, def.lights, by)
		if lit > 0:
			field.stats["plants_lit"] = int(field.stats.get("plants_lit", 0)) + lit
	return s


## Lays the patch `ab` leaves where it meets a surface at `hit` (a
## `surface_hit` result) (server). Returns the patch or null.
func lay_for(ab: AbilityDef, hit: Array, by := 0) -> PatchSpot:
	if hit.is_empty():
		return null
	var water := bool(hit[1])
	var id := ab.water_patch if water else ab.patch
	if id == &"":
		return null
	return lay(PatchDef.load_by_id(id), hit[0], water, by)


## One breath hit pass of `d` (server): its patch where the cone's middle
## (or else its lower edge) meets land or water. Returns where it met them
## (a `surface_hit` result; [] when it has no patch and does not water, or
## met nothing).
func breath(d: Dragon, ab: AbilityDef, origin: Vector3, dir: Vector3) -> Array:
	if ab.patch == &"" and ab.water_patch == &"" and ab.plant_effect != &"water":
		return []
	var hit := breath_hit(ab, origin, dir)
	lay_for(ab, hit, d.net_id)
	return hit


## Where a breath's cone meets land or water: its middle, or else (aimed
## level) its lower edge. A `surface_hit` result.
func breath_hit(ab: AbilityDef, origin: Vector3, dir: Vector3) -> Array:
	var hit := surface_hit(origin, dir, ab.reach)
	if hit.is_empty():
		# Aimed level: the lower edge of the cone may still reach the ground.
		var up := Vector3.UP - dir * dir.dot(Vector3.UP)
		if up.length_squared() > 0.01:
			var low := (dir * cos(ab.cone_angle) - up.normalized() * sin(ab.cone_angle)).normalized()
			hit = surface_hit(origin, low, ab.reach)
	return hit


## A shot came down at `at` (server): its patch there; over water on the
## surface; hitting something in the air, on the ground just under it.
func shot_landed(ab: AbilityDef, at: Vector3, ground: bool, by := 0) -> void:
	if ab.patch == &"" and ab.water_patch == &"":
		return
	var hit := surface_hit(at + Vector3.UP * 0.5, Vector3.DOWN, 1.5 if ground else SHOT_DROP + 0.5)
	if hit.is_empty() and ground:
		hit = [at, false]
	lay_for(ab, hit, by)


## Where a ray from `origin` along `dir` first meets land or the water
## surface within `reach` (m): [point, on water], or [] when it meets
## neither.
func surface_hit(origin: Vector3, dir: Vector3, reach: float) -> Array:
	var prev := origin
	var steps := ceili(reach / RAY_STEP)
	for i in range(1, steps + 1):
		var p := origin + dir * minf(i * RAY_STEP, reach)
		if p.y <= TerrainShape.SEA_LEVEL and prev.y > TerrainShape.SEA_LEVEL - 0.001:
			var t := (prev.y - TerrainShape.SEA_LEVEL) / maxf(prev.y - p.y, 0.0001)
			var w := prev.lerp(p, clampf(t, 0.0, 1.0))
			w.y = TerrainShape.SEA_LEVEL
			if _world.shape.water_depth_at(w.x, w.z) > 0.0 and _world.terrain_sdf(w) > 0.0:
				return [w, true]
		if _world.terrain_sdf(p) < 0.0:
			return [AbilityRules.landing_point(prev, p, _world.terrain_sdf), false]
		prev = p
	return []


## A pass of `dt` seconds (server): whatever is in a patch is slowed, hurt
## and set burning.
func _pass(now: float, dt: float) -> void:
	var sim := session.fauna.sim
	if sim != null:
		for c: Creature in sim.creatures.values():
			if c.state == Creature.State.HELD or c.health <= 0.0:
				continue
			var spots := field.at(c.position + Vector3.UP * 0.3, minf(CombatRules.radius(c), PatchField.SLACK))
			if spots.is_empty():
				continue
			var fx := _sum(spots)
			if fx.slow < 1.0:
				c.effects.slow(fx.slow, SLOW_HOLD)
			if fx.burns:
				c.effects.ignite(FireRules.AFTER_BURN_DPS, FireRules.AFTER_BURN_SECONDS, -fx.by, fx.at)
			if fx.dps > 0.0:
				c.scared = maxf(c.scared, 2.0)
				session.fauna.damage(c.id, fx.dps * dt, -fx.by, true, fx.at)
			_count("creature_passes")
	for d: Dragon in session.dragons.values():
		if d.vitals.dead or d.is_egg():
			continue
		var spots := field.at(d.global_position + Vector3.UP * 0.3, minf(CombatRules.dragon_radius(d.def), PatchField.SLACK))
		if spots.is_empty():
			continue
		var fx := _sum(spots)
		var npc := session.npc_of(d)
		var player: NetPlayer = session.players.get(d.owner_peer)
		var effects: StatusEffects = npc.effects if npc != null else player.effects if player != null and player.dragon == d else null
		# A player's dragon is slowed by the machine that moves it (its copy
		# of the patches); an NPC's here.
		if npc != null and fx.slow < 1.0:
			npc.effects.slow(fx.slow, SLOW_HOLD)
		var by: Dragon = session.dragons.get(fx.by) if fx.by != d.net_id else null
		if fx.dps > 0.0:
			session.combat.hurt_dragon(d, fx.dps * dt, by)
		if fx.burns and effects != null:
			effects.ignite(FireRules.AFTER_BURN_DPS * (1.0 - d.def.fire_resist), FireRules.AFTER_BURN_SECONDS, -fx.by, fx.at)
		_count("dragon_passes")
	for b: PlayerBody in session.bodies.values():
		var h := b as HumanBody
		if h == null or h.vitals.dead:
			continue
		var spots := field.at(h.global_position + Vector3.UP * 0.3, minf(h.hit_radius(), PatchField.SLACK))
		if spots.is_empty():
			continue
		var fx := _sum(spots)
		var by: Dragon = session.dragons.get(fx.by)
		if fx.dps > 0.0:
			session.combat.hurt_body(h, fx.dps * dt, Vector3.INF, by)
		var player: NetPlayer = session.players.get(h.owner_peer)
		if fx.burns and player != null:
			player.effects.ignite(FireRules.AFTER_BURN_DPS, FireRules.AFTER_BURN_SECONDS, -fx.by, fx.at)
		_count("human_passes")


## What the patches a body is in do together: the strongest slow, the sum
## of their damage, whether any burns; who laid the one that hurts most.
func _sum(spots: Array[PatchSpot]) -> Dictionary:
	var out := {"slow": 1.0, "dps": 0.0, "burns": false, "by": 0, "at": spots[0].position}
	var top := -1.0
	for s in spots:
		out.slow = minf(out.slow, s.def.slow)
		out.dps += s.def.damage_per_second
		out.burns = out.burns or s.def.burns
		var weight := s.def.damage_per_second + (1.0 if s.def.burns else 0.0)
		if weight > top:
			top = weight
			out.by = s.by
			out.at = s.position
	return out


## Feet of the bodies this machine moves: its own player body (and on the
## server, every player body it simulates).
func _simulated_feet() -> PackedVector3Array:
	var out := PackedVector3Array()
	for b: PlayerBody in session.bodies.values():
		if b.simulated:
			out.append(b.global_position)
	return out


func _count(what: String) -> void:
	field.stats[what] = int(field.stats.get(what, 0)) + 1


## Sends each remote player the patches near it when they changed (or on
## a full resend, when there are any).
func _send(full: bool) -> void:
	if session.config.mode == NetConfig.Mode.SINGLEPLAYER or not _connected():
		return
	var now := session.server_seconds()
	for player: NetPlayer in session.players.values():
		if player.body.simulated:
			continue
		var last: int = _sent.get(player.peer_id, -1)
		if last == field.version and not (full and not field.patches.is_empty()):
			continue
		_sent[player.peer_id] = field.version
		patch_sync.rpc_id(player.peer_id, field.records(now, player.body.global_position, SEND_RANGE))


## Server: forget a player who left.
func forget_peer(peer: int) -> void:
	_sent.erase(peer)


func _connected() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## Client: the patches near this player.
@rpc("authority", "call_remote", "reliable")
func patch_sync(records: Array) -> void:
	if field != null:
		field.set_records(records, session.server_seconds())

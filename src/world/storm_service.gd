class_name StormService
extends Node
## The storm on the server: starts one now and then near a player (or from
## the console), forgets it when it is over, and (StormRules) strikes
## lightning in it. The storm itself is World.storm (every machine); the
## server sends it with the time sync. Child of Session ("Storms") on every
## machine. See docs/design/storms.md.

## Physics ticks between steps (once a second at 60).
const STEP_TICKS := 60
## Physics ticks between lightning steps (10 a second at 60).
const STRIKE_TICKS := 6
## Strikes are sent to players within this (m) of them.
const SEND_RANGE := LightningView.HEAR_RANGE
## Damage that kills anything (times its health; the damage ratios still
## apply, so creative mode spares a player).
const KILL := 1000.0

var session: Session
## Lightning strikes so far (server: struck; client: drawn) and what they killed.
var stats := {"strikes": 0, "kills": 0, "fires": 0, "drawn": 0}

var _rng := RandomNumberGenerator.new()
var _next_check := -INF
var _view: LightningView


func _init(p_session: Session = null) -> void:
	session = p_session
	_rng.randomize()


func storm() -> StormState:
	return session.world.storm if session != null and session.world != null else null


func defs() -> Array:
	return ContentRegistry.all("storms")


## Server, once a second: forget a storm that is over, look for a new one
## once an in-game hour.
func server_tick(tick: int) -> void:
	if tick % STRIKE_TICKS == 0:
		_lightning(float(STRIKE_TICKS) / Engine.physics_ticks_per_second)
	if tick % STEP_TICKS != 0:
		return
	var s := storm()
	if s == null:
		return
	var clock := session.world.clock
	var now := clock.seconds
	if s.active() and now > s.end_time():
		s.clear()
	if _next_check == -INF:
		_next_check = now + clock.day_length * StormRules.CHECK_HOURS / 24.0
	elif now >= _next_check:
		_next_check = now + clock.day_length * StormRules.CHECK_HOURS / 24.0
		_maybe_start(now)


func _maybe_start(now: float) -> void:
	var s := storm()
	if not StormRules.may_start(s, now, session.world.clock.day_length, session.players.size()):
		return
	if _rng.randf() >= StormRules.start_chance(defs(), session.settings.storms):
		return
	var def := StormRules.pick_def(defs(), _rng.randf())
	var who: Array = session.players.values()
	if def == null or who.is_empty():
		return
	var player: NetPlayer = who[_rng.randi() % who.size()]
	var p := player.body.global_position
	s.begin_near(def, Vector2(p.x, p.z), now, _rng)
	print("[storm] %s starts near %s" % [def.id, player.player_name])


## Server: starts a storm of kind `id` (&"": the first) round `at` (its
## middle the spawn distance away, heading near), or with `here` on top of
## `at`. Returns a message.
func start_storm(at: Vector3, id: StringName = &"", here: bool = false) -> String:
	if not session.is_server():
		return "Only the server starts storms"
	var def: StormDef = ContentRegistry.get_def("storms", id) if id != &"" else StormRules.pick_def(defs(), 0.0)
	if def == null:
		return "Unknown storm kind '%s' (storm list)" % id
	var s := storm()
	var now := session.world.clock.seconds
	if here:
		s.begin_at(def, Vector2(at.x, at.z), now, _rng)
	else:
		s.begin_near(def, Vector2(at.x, at.z), now, _rng)
	return "Storm started: " + s.describe(Vector2(at.x, at.z), now)


## Server: lets the storm die away. Returns a message.
func stop_storm() -> String:
	if not session.is_server():
		return "Only the server stops storms"
	var s := storm()
	var now := session.world.clock.seconds
	if not s.is_on(now):
		return "No storm"
	s.stop(now)
	return "The storm dies away over %.0f s" % (s.end_time() - now)


# --- Lightning (docs/design/storms.md, "Lightning") ----------------------------

func _lightning(dt: float) -> void:
	var s := storm()
	if s == null or session.world == null:
		return
	var now := session.world.clock.seconds
	if not s.is_on(now):
		return
	# Few strikes while it builds up or dies away.
	for i in StormRules.strikes_due(s.def, dt * s.ramp(now), _rng.randf()):
		var at := pick_point()
		if at != Vector3.INF:
			strike(at)


## Server: where the next bolt comes down: `target_share` of the time near
## something standing in the storm, else a random spot in it. INF if none.
func pick_point() -> Vector3:
	var s := storm()
	var now := session.world.clock.seconds
	if not s.is_on(now):
		return Vector3.INF
	if _rng.randf() < s.def.target_share:
		var standing := standing_in_storm()
		if not standing.is_empty():
			var t: Vector3 = standing[_rng.randi() % standing.size()]
			var p := StormRules.aim_near(s.def, Vector2(t.x, t.z), _rng)
			var ground := ground_y(p)
			# Up on something (a tree's crown, a wall): the bolt comes down there.
			return Vector3(p.x, t.y if t.y > ground - 3.0 else ground, p.y)
	var q := StormRules.random_point(s, now, _rng)
	if q == Vector2.INF:
		return Vector3.INF
	return Vector3(q.x, ground_y(q), q.y)


## The ground's height (the sea's surface on water) at x, z.
func ground_y(p: Vector2) -> float:
	return maxf(session.world.shape.height_at(p.x, p.y), TerrainShape.SEA_LEVEL)


## Feet of everything standing (not flying) where the storm is strong.
func standing_in_storm() -> Array[Vector3]:
	var s := storm()
	var now := session.world.clock.seconds
	var out: Array[Vector3] = []
	var strong := func(p: Vector3) -> bool:
		return s.strength_at(Vector2(p.x, p.z), now) >= StormRules.STRIKE_STRENGTH
	for d: Dragon in session.dragons.values():
		if not d.vitals.dead and d.motion.mode != DragonMode.AIR and strong.call(d.global_position):
			out.append(d.global_position)
	for b: PlayerBody in session.bodies.values():
		if b is HumanBody and not b.vitals.dead and strong.call(b.global_position):
			out.append(b.global_position)
	var sim := session.fauna.sim if session.fauna != null else null
	if sim != null:
		for c: Creature in sim.creatures.values():
			if c.health > 0.0 and c.state != Creature.State.HELD and not c.is_fish() and strong.call(c.position):
				out.append(c.position)
	return out


## Server: a bolt comes down at `at`: kills what stands within reach (a
## flier is passed through), may light a fire, is sent to the players near.
## Returns what it struck ({"dragons", "humans", "creatures": counts, "fire"}).
func strike(at: Vector3) -> Dictionary:
	var s := storm()
	var def: StormDef = s.def if s.active() else StormRules.pick_def(defs(), 0.0)
	var hit := {"dragons": 0, "humans": 0, "creatures": 0, "fire": false}
	stats["strikes"] = int(stats["strikes"]) + 1
	for d: Dragon in session.dragons.values():
		if d.vitals.dead:
			continue
		if StormRules.is_struck(def, at, d.global_position, CombatRules.dragon_radius(d.def), d.motion.mode == DragonMode.AIR):
			session.combat.hurt_dragon(d, d.vitals.health.max_value * KILL)
			if d.vitals.dead:
				hit["dragons"] = int(hit["dragons"]) + 1
	for b: PlayerBody in session.bodies.values():
		var h := b as HumanBody
		if h == null or h.vitals.dead:
			continue
		if StormRules.is_struck(def, at, h.global_position, h.hit_radius(), false):
			session.combat.hurt_body(h, h.vitals.health.max_value * KILL)
			if h.vitals.dead:
				hit["humans"] = int(hit["humans"]) + 1
	var sim := session.fauna.sim if session.fauna != null else null
	if sim != null:
		for c: Creature in sim.creatures.values():
			if c.health <= 0.0 or c.state == Creature.State.HELD or c.is_fish():
				continue
			if StormRules.is_struck(def, at, c.position, CombatRules.radius(c), false):
				if session.fauna.damage(c.id, KILL * maxf(c.health, 1.0)):
					hit["creatures"] = int(hit["creatures"]) + 1
	stats["kills"] = int(stats["kills"]) + int(hit["dragons"]) + int(hit["humans"]) + int(hit["creatures"])
	if session.fires != null and _rng.randf() < def.fire_chance:
		hit["fire"] = session.fires.strike(at, 10.0) > 0
		if hit["fire"]:
			stats["fires"] = int(stats["fires"]) + 1
	var bolt_seed := _rng.randi()
	if session.local_body != null:
		show_strike(at, bolt_seed)
	if session.config.mode != NetConfig.Mode.SINGLEPLAYER and _connected():
		for player: NetPlayer in session.players.values():
			if player.body.simulated:
				continue
			var p := player.body.global_position
			if Vector2(p.x - at.x, p.z - at.z).length() <= SEND_RANGE:
				storm_strike.rpc_id(player.peer_id, at, bolt_seed)
	return hit


func _connected() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## Client: a strike the server sent.
@rpc("authority", "call_remote", "unreliable")
func storm_strike(at: Vector3, bolt_seed: int) -> void:
	show_strike(at, bolt_seed)


## Any machine with a player: draws a strike and sends its thunder.
func show_strike(at: Vector3, bolt_seed: int) -> void:
	stats["drawn"] = int(stats["drawn"]) + 1
	var v := view()
	if v != null:
		v.strike(at, bolt_seed)


## The bolt drawer (null without a renderer or a world).
func view() -> LightningView:
	if _view == null and World.has_visuals() and session.world != null:
		_view = LightningView.new(session.world, session.cues)
		_view.name = "Lightning"
		session.world.add_child(_view)
	return _view

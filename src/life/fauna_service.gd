class_name FaunaService
extends Node
## The animals of a session, at /root/Main/Session/Fauna on every machine.
## Server: runs the FaunaSim (every SIM_EVERY ticks), applies its events
## (corpses, bites on dragons, predators eating) and tells each client about
## the animals near its dragon (Interest; roster reliable, states 10 per
## second unreliable). Everyone with a screen draws what it knows through
## the World's FaunaLayer. See docs/design/fauna.md.

## Physics ticks per simulation step (10 per second: the rate clients are
## sent states at; performance pass).
const SIM_EVERY := 6
## Physics ticks between spawner updates (once a second).
const SPAWN_EVERY := 60
## Physics ticks between updates to each client (10 per second).
const SEND_EVERY := 6
## Physics ticks between checks for rotted corpses (1 per second).
const ROT_EVERY := 60
const ENTER_RANGE := 300.0
const LEAVE_RANGE := 350.0
## The host draws animals within this distance of its camera focus.
const DRAW_RANGE := 350.0
const CHANNEL_STATES := 4
## Seconds between an animal's cries while it is hurt.
const CRY_EVERY := 0.8

var session: Session
## Server only.
var sim: FaunaSim
var spawner: FaunaSpawner
## Server: whether animals appear by themselves near players (FaunaSpawner).
var spawning := true
## Server: the castles' humans (GarrisonService).
var garrisons: GarrisonService
## Server: the farms' pen animals (FarmAnimalService).
var farm_animals: FarmAnimalService
## Server: the farms' fields and farmers (FarmWorkService).
var farm_work: FarmWorkService
## Server: castles' sallies to their farms (SallyService).
var sallies: SallyService
## Server: farm id -> its road's drawn line, the farm's end first.
var _farm_roads := {}
## Server: the last corpse made (CombatService picks it up after a kill).
var last_corpse: FoodItem
## Server: slowest server_tick so far (µs), for the `fauna` command and tests.
var max_tick_usec := 0
## Server: animals stand still (still drawn) — for screenshots and tests.
var paused := false
## Server: peer -> Interest.
var _interest := {}
## Server: ids the host's own screen shows.
var _drawn := {}
## Client: id -> FaunaDef of the animals the server told us about.
var known := {}
## Client: id -> latest CreatureState (tests read it).
var last_states := {}


func _init(p_session: Session = null) -> void:
	session = p_session


## Called by the Session once the world exists.
func start(world: World) -> void:
	if session.is_server():
		sim = FaunaSim.new(WorldCreatureTerrain.new(world))
		var castles := world.castle_sites()
		sim.castles = func(id: StringName) -> CastleSite: return castles.by_id(id)
		garrisons = GarrisonService.new(sim, castles)
		var faunas: Array[FaunaDef] = []
		faunas.assign(ContentRegistry.all("fauna"))
		spawner = FaunaSpawner.new(world.world_seed, faunas, world.biome_at, sim.terrain)
		garrisons.spawner = spawner
		farm_animals = FarmAnimalService.new(sim, world.farm_sites())
		sim.farms = farm_animals.find
		farm_animals.spawner = spawner
		farm_work = FarmWorkService.new(world.farm_sites(), sim)
		farm_work.castle_store = garrisons.buy_load
		farm_work.castle_coin = garrisons.rent_in
		sim.farm_works = func(id: StringName) -> FarmWork:
			var f := farm_animals.find(id)
			return farm_work.work_of(f) if f != null else null
		sim.farm_herds = func(id: StringName) -> FarmHerds:
			var f := farm_animals.find(id)
			return farm_animals.herds_of(f) if f != null else null
		sim.farm_paths = func(id: StringName) -> FarmPaths:
			var f := farm_animals.find(id)
			return farm_work.paths_of(f) if f != null else null
		sim.hours = func() -> float: return ProduceRules.hours_of(world.clock)
		sallies = SallyService.new(garrisons, farm_work, world.road_net())
		sim.farm_road = func(id: StringName) -> PackedVector3Array: return farm_road(id)
		# Phase 28: an empty castle's farms send recruits; with no farmer
		# left either it is a ruin.
		garrisons.farms = farm_work.farmers_of
		# Phase 29: castles eat from their store, stocked from their farms.
		garrisons.farm_styles = farm_work.styles_of
		garrisons.farms_advance = farm_work.advance_farms_of
		garrisons.farm_road = func(id: StringName) -> PackedVector3Array: return farm_road(id)
	if world.fauna_layer != null:
		world.fauna_layer.find_dragon = func(id: int) -> Dragon: return session.dragons.get(id)


func layer() -> FaunaLayer:
	return session.world.fauna_layer if session.world != null else null


# --- Server -------------------------------------------------------------------

## Server, every physics tick (after the dragons moved).
func server_tick(tick: int) -> void:
	if sim == null:
		return
	var t0 := Time.get_ticks_usec()
	_server_tick(tick)
	max_tick_usec = maxi(max_tick_usec, Time.get_ticks_usec() - t0)


func _server_tick(tick: int) -> void:
	if tick % ROT_EVERY == 0:
		rot_items()
	if tick % SPAWN_EVERY == 0 and spawning:
		var t := Time.get_ticks_usec()
		spawner.update(_viewers(), sim, session.server_seconds())
		PerfStats.since(&"fauna_spawn", t)
	if tick % SPAWN_EVERY == 0:
		var t := Time.get_ticks_usec()
		var clock := session.world.clock
		var days := float(SPAWN_EVERY) / Engine.physics_ticks_per_second * clock.rate() / maxf(clock.day_length, 0.001)
		garrisons.eat_all(ProduceRules.hours_of(clock))
		garrisons.regrow(days)
		farm_work.regrow(days)
		farm_animals.regrow(days)
		garrisons.update(_viewers())
		tell_castles()
		PerfStats.since(&"garrisons", t)
		t = Time.get_ticks_usec()
		farm_animals.update(_viewers())
		PerfStats.since(&"farm_animals", t)
		t = Time.get_ticks_usec()
		farm_work.update(_viewers(), ProduceRules.hours_of(clock))
		PerfStats.since(&"farm_work", t)
		t = Time.get_ticks_usec()
		if not sallies.sallies.is_empty():
			sallies.update(session.server_seconds(), _dragon_positions(), _viewers())
		PerfStats.since(&"sallies", t)
	if tick % SIM_EVERY == 0:
		var t := Time.get_ticks_usec()
		if not paused:
			_step(float(SIM_EVERY) / Engine.physics_ticks_per_second)
		_draw_local()
		PerfStats.since(&"fauna_step", t)
	if tick % SEND_EVERY == 0 and session.config.mode != NetConfig.Mode.SINGLEPLAYER:
		var t := Time.get_ticks_usec()
		_send()
		PerfStats.since(&"fauna_send", t)


## A new animal (server). Returns it.
func spawn(def: FaunaDef, scale: float, pos: Vector3, group: int = 0, yaw: float = 0.0) -> Creature:
	return sim.spawn(def, scale, pos, group, yaw)


## Removes an animal without a corpse (despawning, commands).
func remove(id: int) -> void:
	sim.remove(id)


## Hurts an animal (`breath`: an ability's hit, which a human's
## breath_resist softens; `from`: where it came from, for a shield); a
## kill leaves a corpse. Returns true on a kill.
func damage(id: int, amount: float, killer: int = 0, breath: bool = false, from: Vector3 = Vector3.INF) -> bool:
	var c: Creature = sim.creatures.get(id)
	var before := c.health if c != null else 0.0
	var killed := sim.damage(id, amount, killer, breath, from)
	if c != null:
		amount = before - maxf(c.health, 0.0)
	if c != null and amount > 0.0:
		if killer < 0 and session.orders != null:
			session.orders.note_struck(-killer, HostileRules.creature_key(id))
		var at := CombatRules.centre(c)
		if not c.def.is_siege():
			session.blood("c%d" % id, at, minf(amount, before), c.def.length * c.scale / 1.6)
		session.cue_gated("hit c%d" % id, CombatService.HIT_SOUND_EVERY, &"hit", at, clampf(0.4 + amount / 25.0, 0.4, 1.0),
				c.def.length * c.scale / 1.6)
		if not killed and c.def.cry_sound != &"":
			session.cue_gated("cry c%d" % id, CRY_EVERY, c.def.cry_sound, at, 0.8, c.scale)
	_apply(sim.take_events())
	return killed


## A farm's road to its castle as a drawn line, the farm's end first
## (routed once on first ask; empty: no road or no way over the land).
func farm_road(id: StringName) -> PackedVector3Array:
	if not _farm_roads.has(id):
		var line := PackedVector3Array()
		var farm := farm_work.find(id) if farm_work != null else null
		var roads := session.world.road_net() if session.world != null else null
		var edge := roads.road_of_farm(farm) if roads != null and farm != null else null
		if edge != null:
			roads.route_of(edge)
			line = RoadFollow.line_from(edge, id)
		_farm_roads[id] = line
	return _farm_roads[id]


## Where the living dragons are (players' and NPCs', not eggs).
func _dragon_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for player: NetPlayer in session.players.values():
		if player.dragon != null and not player.body.vitals.dead:
			out.append(player.body.global_position)
	for npc: NpcDragon in session.npcs.values():
		if not npc.dragon.vitals.dead and not npc.dragon.is_egg():
			out.append(npc.dragon.global_position)
	return out


## Where the players' bodies are.
func _viewers() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for player: NetPlayer in session.players.values():
		out.append(player.body.global_position)
	return out


func _step(dt: float) -> void:
	var viewers := _viewers()
	var dragons: Array[Dictionary] = []
	for player: NetPlayer in session.players.values():
		# What they sense of each player's body (PlayerBody.target_record).
		if not player.body.vitals.dead:
			dragons.append(player.body.target_record())
	# NPC dragons: animals take them as they take players' (fear the big,
	# predators go for the small).
	# An egg in a nest is seen by the raiders of that nest only.
	var ranks := session.raids.ranks
	for npc: NpcDragon in session.npcs.values():
		var d := npc.dragon
		if not d.vitals.dead and (not d.is_egg() or ranks.has(d.net_id)):
			var e := d.target_record()
			e["raid_only"] = d.is_egg()
			dragons.append(e)
	if not ranks.is_empty():
		for e in dragons:
			if ranks.has(e["id"]):
				e["raid"] = ranks[e["id"]]
	# In fog, or closer still in a steam cloud: seen only from near by.
	for e in dragons:
		var metres := session.world.fog.seen_from(e["id"], e["position"])
		if metres < INF:
			e["seen"] = metres
	var patches := session.patches.field
	if patches != null and not patches.patches.is_empty():
		for e in dragons:
			if session.patches.hides(e["position"]):
				e["seen"] = PatchField.HIDE_SEEN
	var corpses: Array[Dictionary] = []
	for item: FoodItem in session.world.items.items.values():
		if item.is_corpse() and item.carried_by == 0:
			corpses.append({"id": item.id, "position": item.position})
	_apply(sim.step(dt, viewers, dragons, corpses))


func _apply(events: Array[Dictionary]) -> void:
	for e in events:
		match e["type"]:
			"died":
				if not garrisons.died(e["creature"]) and not farm_animals.died(e["creature"]) and not farm_work.died(e["creature"]):
					spawner.record_death(e["creature"], session.server_seconds())
				var dead: Creature = e["creature"]
				if dead.def.is_siege():
					# It breaks apart.
					session.cue(&"rock_crash", CombatRules.centre(dead), 1.0, 0.7)
				if dead.def.cry_sound != &"":
					# Its last cry: longer-drawn (lower) than when hurt.
					session.cue(dead.def.cry_sound, CombatRules.centre(dead), 1.0, dead.scale * 1.5)
				corpse_of(e["creature"])
				var killer := int(e.get("killer", 0))
				if killer < 0:
					var c: Creature = e["creature"]
					var peer := session.hunting.peer_of_dragon(-killer)
					var hunted := peer != 0 and session.hunting.take_mark(peer, c.id)
					session.give_xp_to_body(-killer, LevelRules.creature_kill_xp(c.def, hunted), "%s a %s" % ["hunted" if hunted else "killed", c.def.id])
				tell_castles()
			"farm_alarm":
				sallies.alarm(e["farm"], session.server_seconds())
			"shout":
				var who: Creature = e["creature"]
				if who.def.cry_sound != &"":
					session.cue(who.def.cry_sound, CombatRules.centre(who), 1.0, who.scale * 0.8)
			"shoot":
				var shooter: Creature = e["creature"]
				session.abilities.fire_from(e["ability"], e["origin"], e["velocity"], shooter.id)
			"bite_dragon":
				var d: Dragon = session.dragons.get(e["dragon"])
				var other: PlayerBody = session.bodies.get(e["dragon"])
				if d == null and other != null:
					session.combat.hurt_body(other, e["damage"], (e["creature"] as Creature).position)
				if d != null:
					var was_dead := d.vitals.dead
					session.combat.hurt_dragon(d, e["damage"])
					var by: Creature = e["creature"]
					sim.dragon_attacked(by.id)
					if session.orders != null:
						session.orders.note_hurt(d.net_id, HostileRules.creature_key(by.id))
					# Only the bite that strikes it down counts (two raiders may bite in one step).
					if by.raid != 0 and d.vitals.dead and not was_dead:
						session.raids.struck(by.raid, d.net_id)
			"eat":
				var item: FoodItem = session.world.items.items.get(e["item"])
				if item != null:
					item.left -= float(e["food"]) / maxf(item.total_food(), 1.0)
					item.version += 1
					if item.left <= 0.0001:
						session.remove_food(item.id)


## Castles cleared or emptied since the last call: XP and messages.
func tell_castles() -> void:
	for id in garrisons.take_cleared():
		castle_cleared(garrisons.find(id))
	for id in garrisons.take_emptied():
		castle_emptied(garrisons.find(id))


## Strikes off the farmers of the farms of castles an old save left cleared
## (castles.json format 4's "farms_emptied"; once, after loading).
func empty_old_farms() -> void:
	if garrisons == null or farm_work == null:
		return
	for id in garrisons.farms_to_empty:
		var site := garrisons.find(id)
		if site != null:
			farm_work.empty_farms_of(site)
	garrisons.farms_to_empty.clear()


## A castle's last soldier died while its farms still have farmers
## (server): a message to every player within GarrisonService.ENTER of it.
func castle_emptied(site: CastleSite) -> void:
	if site == null:
		return
	var name := site.def.display_name if site.def.display_name != "" else String(site.def.id)
	for player: NetPlayer in session.players.values():
		var d := player.dragon
		if d == null or d.vitals.dead or CastleSites.flat(site.centre, d.global_position) > GarrisonService.ENTER:
			continue
		session.nesting.tell(player.peer_id, PackedStringArray(["Every soldier of the %s is dead. Its farms will send new ones." % name.to_lower()]), true)


## A castle's last human died and its farms have no farmer left (server):
## XP and a message to every player within GarrisonService.ENTER of it.
func castle_cleared(site: CastleSite) -> void:
	if site == null:
		return
	var name := site.def.display_name if site.def.display_name != "" else String(site.def.id)
	for player: NetPlayer in session.players.values():
		var d := player.dragon
		if d == null or d.vitals.dead or CastleSites.flat(site.centre, d.global_position) > GarrisonService.ENTER:
			continue
		var gain := session.give_xp(player, site.def.clear_xp, "cleared %s %s" % [site.def.id, site.id])
		session.nesting.tell(player.peer_id, PackedStringArray(["%s cleared: no soldier or farmer is left. It is a ruin for good. +%.0f XP" % [name, gain]]), true)


## Puts the corpse of `c` where it died (server). Returns the item.
func corpse_of(c: Creature) -> FoodItem:
	# A cat killed up a plain tree or on a trunk falls to its foot.
	if CatClimb.in_tree(c) and (c.tree["site"] == null or c.tree_climb != 0):
		return make_corpse(c.def, c.scale, c.tree["foot"])
	return make_corpse(c.def, c.scale, c.position)


## Puts a fresh corpse of a `def` animal of this size at `pos` (the ground
## under its middle; server). Returns the item, or null if its meat is unknown.
func make_corpse(def: FaunaDef, scale: float, pos: Vector3) -> FoodItem:
	var food := FoodDef.load_by_id(def.meat_food)
	if food == null:
		return null
	var item := FoodItem.new(0, food, pos)
	item.fauna = def.id
	item.scale = scale
	item.portions = def.meat_for(scale) / maxf(food.food, 0.001)
	item.rot_at = session.world.clock.seconds + def.rot_seconds
	last_corpse = session.add_item(item)
	return last_corpse


## Removes the items whose time is up: rotted corpses, carried or not (server).
## Returns how many went.
func rot_items() -> int:
	var now := session.world.clock.seconds
	var gone: Array[int] = []
	for item: FoodItem in session.world.items.items.values():
		if item.is_rotten(now):
			gone.append(item.id)
		elif item.shown != item.look(now):
			item.shown = item.look(now)  # thawed
			item.version += 1
	for id in gone:
		session.remove_food(id)
	return gone.size()


## The host's (or singleplayer's) own screen: show the animals near its focus.
func _draw_local() -> void:
	var fl := layer()
	if fl == null:
		return
	var focus := _focus()
	var now := Time.get_ticks_msec() / 1000.0
	var seen := {}
	for c: Creature in sim.creatures.values():
		if c.position.distance_to(focus) > DRAW_RANGE:
			continue
		seen[c.id] = true
		if not _drawn.has(c.id):
			fl.show_creature(c.id, c.def, c.scale)
		fl.push_state(CreatureState.capture(c), now)
	for id: int in _drawn:
		if not seen.has(id):
			fl.hide_creature(id)
	_drawn = seen


func _focus() -> Vector3:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		return cam.global_position
	return session.local_body.global_position if session.local_body != null else Vector3.ZERO


func _send() -> void:
	var positions := {}
	for c: Creature in sim.creatures.values():
		positions[c.id] = c.position
	# Each animal's state is packed once, for every client that sees it.
	var packed := {}
	for player: NetPlayer in session.players.values():
		if player.body.simulated:
			continue
		var peer := player.peer_id
		if not _interest.has(peer):
			var fresh := Interest.new()
			fresh.enter_range = ENTER_RANGE
			fresh.leave_range = LEAVE_RANGE
			_interest[peer] = fresh
		var interest: Interest = _interest[peer]
		var change := interest.update(player.body.global_position, positions)
		var entered := []
		for id: int in change["enter"]:
			var c: Creature = sim.creatures[id]
			entered.append([id, String(c.def.id), c.scale])
		if not entered.is_empty() or not change["leave"].is_empty():
			creature_roster.rpc_id(peer, entered, PackedInt32Array(change["leave"]))
		var bytes := PackedByteArray()
		for id: int in interest.visible:
			if not packed.has(id):
				var one: Array[CreatureState] = [CreatureState.capture(sim.creatures[id])]
				packed[id] = CreatureState.pack_all(one)
			bytes.append_array(packed[id])
		if not bytes.is_empty():
			creature_states.rpc_id(peer, bytes)


## Server: forget a player who left.
func forget_peer(peer: int) -> void:
	_interest.erase(peer)


## Server: how many animals a client has been told about (tests).
func seen_by(peer: int) -> int:
	var interest: Interest = _interest.get(peer)
	return 0 if interest == null else interest.visible.size()


# --- Client -------------------------------------------------------------------

## Client: animals that came into range ([id, fauna id, scale]) and left.
@rpc("authority", "call_remote", "reliable")
func creature_roster(entered: Array, gone: PackedInt32Array) -> void:
	_known_gone(gone)
	for e: Variant in entered:
		if e is Array and (e as Array).size() == 3:
			var def := FaunaDef.find(StringName(str(e[1])))
			if def != null:
				known[int(e[0])] = def
				if layer() != null:
					layer().show_creature(int(e[0]), def, float(e[2]))


@rpc("authority", "call_remote", "unreliable_ordered", CHANNEL_STATES)
func creature_states(bytes: PackedByteArray) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for s in CreatureState.unpack_all(bytes):
		if known.has(s.id):
			last_states[s.id] = s
			if layer() != null:
				layer().push_state(s, now)


func _known_gone(gone: PackedInt32Array) -> void:
	for id in gone:
		known.erase(id)
		last_states.erase(id)
		if layer() != null:
			layer().hide_creature(id)

class_name AbilityService
extends Node
## Dragon abilities (the ability key, `Q`), at /root/Main/Session/Abilities
## on every machine. A held breath is a flag on the dragon (DragonState
## FLAG_BREATH, its owner decides it from its own copy of the bar, the
## server re-checks it); the server spends the bar. A projectile is asked
## for on the press; the server shoots it, flies it and tells clients the
## launch, which they replay for the picture. The server decides what is
## hit: 10 times a second everything in a breath cone (animals, other
## dragons whether played or not, corpses, edible plants), and whatever a shot touches or lands
## next to (with a crater where it hits the ground). Slow and push on a
## dragon are sent to the machine that moves it. See docs/design/abilities.md.
## Humans and siege engines shoot too (`fire_from`): their shots hurt only
## dragons, knock no craters and are sent only to peers near them. See
## docs/design/siege.md.

## Physics ticks between breath hit passes (10 a second at 60 ticks).
const HIT_EVERY := 6
## A shot no dragon fired is sent only to peers whose dragon is this near (m).
const SHOT_SEND_RANGE := 600.0

var session: Session
## Every machine: shots in flight, id -> Projectile.
var projectiles := {}
## Server: where the last shot came down (for tests), and how many have.
var last_landing := Vector3.INF
var landings := 0
## Server: what abilities did to the world, for tests and the `ability`
## command: "plants_burnt", "plants_watered", "corpses_cooked",
## "corpses_frozen", "shot_hits", "craters", "stone_hits" (castle walls), "wood_hits" (farm buildings); shots no dragon fired:
## "human_shots", "human_hits".
var stats := {}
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
			# The aim of the press goes along: the server's copy of the look
			# trails the client's by the network delay.
			request_shoot.rpc_id(1, d.input.look_yaw, d.input.look_pitch, d.input.first_person)
	if session.is_server():
		var ratios := session.settings.effective()
		var hit_pass := session.tick % HIT_EVERY == 0
		for player: NetPlayer in session.players.values():
			if player.dragon == null:
				_burn(player, ratios, dt)  # a human player set burning
				continue
			if _breathe(player.dragon, ratios.ability_cost, dt):
				player.breath_seconds += dt
			if hit_pass:
				var hit := _breath_hits(player.dragon, ratios.damage_dealt, dt * HIT_EVERY)
				if not hit.is_empty():
					player.ability_hits += 1
					player.last_ability_hit = ", ".join(hit)
			_burn(player, ratios, dt)
		# NPC dragons breathe when whoever runs them sets `breathing`.
		for npc: NpcDragon in session.npcs.values():
			var nd := npc.dragon
			if not nd.breathing:
				continue
			if not _breathe(nd, 1.0, dt):
				nd.breathing = false
				continue
			npc.breath_seconds += dt
			if hit_pass:
				_breath_hits(nd, 1.0, dt * HIT_EVERY)
	_fly(dt)


# --- Server -------------------------------------------------------------------

## One tick of a held breath: spends the bar (server). Returns true when
## the dragon breathed.
func _breathe(d: Dragon, ratio: float, dt: float) -> bool:
	var ab := d.ability
	if ab == null or not ab.is_breath() or not d.breathing or d.vitals.dead or d.vitals.energy.is_empty():
		return false
	d.vitals.energy.add(-AbilityRules.breath_cost(ab, dt, ratio))
	return true


## One pass of a breath's hits (server): everything in the cone in front
## of the mouth takes `dt` seconds of damage and the ability's effect.
## `dealt`: what its damage to animals is multiplied by (a player's
## `damage_dealt`; dragons get theirs in `hurt_dragon`). Returns what was hit.
func _breath_hits(d: Dragon, dealt: float, dt: float) -> PackedStringArray:
	var hit := PackedStringArray()
	var ab := d.ability
	if ab == null or not ab.is_breath() or not d.breathing or d.vitals.dead:
		return hit
	var aim := aim_of(d)
	var origin := aim[0]
	var dir := aim[1]
	var dmg := AbilityRules.breath_damage(ab, dt, dealt)
	var creatures: Array = session.fauna.sim.creatures.values() if session.fauna.sim != null else []
	for c: Creature in creatures:
		var at := CombatRules.centre(c)
		if c.state == Creature.State.HELD or not AbilityRules.in_cone(ab, origin, dir, at, CombatRules.radius(c)):
			continue
		_affect_creature(c, ab, origin, (at - origin).normalized(), d.net_id, dealt)
		hit.append(String(c.def.id))
		if dmg > 0.0:
			session.fauna.damage(c.id, dmg, -d.net_id, true, origin)
	for od in session.combat.dragon_targets(d):
		var at := CombatRules.dragon_centre(od.def, od.global_position)
		if not AbilityRules.in_cone(ab, origin, dir, at, CombatRules.dragon_radius(od.def)):
			continue
		if session.brood.breath_warms(od, d):
			# A fire egg of a player's nest: the breath warms it.
			continue
		hit.append(od.player_name)
		_affect_dragon(od, ab, origin, (at - origin).normalized(), d)
		if dmg > 0.0:
			session.combat.hurt_dragon(od, AbilityRules.breath_damage(ab, dt, 1.0), d)
	for h in session.combat.human_targets(d):
		if not AbilityRules.in_cone(ab, origin, dir, h.hit_centre(), h.hit_radius()):
			continue
		hit.append(h.player_name)
		_affect_human(h, ab, origin, (h.hit_centre() - origin).normalized(), d)
		if dmg > 0.0:
			# A shield raised toward the mouth takes some of it.
			session.combat.hurt_body(h, AbilityRules.breath_damage(ab, dt, 1.0), origin, d)
		var by := _player_of(d.net_id)
		if by != null:
			by.human_hits += 1
	if session.castle_walls.breath(d, ab, origin, dir, dmg) > 0:
		hit.append("castle")
		_count("stone_hits")
	if session.farm_buildings.breath(ab, origin, dir, dmg) > 0:
		hit.append("farm")
		_count("wood_hits")
	# Eggs of the players' nests that this breath warms (also its own: its
	# family is not in `dragon_targets`).
	for y: NestYoung in session.brood.young.values():
		var egg := y.dragon
		if egg.is_egg() and AbilityRules.in_cone(ab, origin, dir, CombatRules.dragon_centre(egg.def, egg.global_position), CombatRules.dragon_radius(egg.def)):
			session.brood.breath_warms(egg, d)
	var now := session.world.clock.seconds
	for item: FoodItem in session.world.items.items.values():
		if not item.is_corpse() or ab.corpse_effect == &"none":
			continue
		if not AbilityRules.in_cone(ab, origin, dir, item.position + Vector3.UP * 0.3, 0.5 * item.scale):
			continue
		if ab.corpse_effect == &"cook" and AbilityRules.cook(item):
			_count("corpses_cooked")
		elif ab.corpse_effect == &"freeze" and AbilityRules.freeze(item, now, ab.corpse_seconds):
			_count("corpses_frozen")
	if ab.plant_effect != &"none" and session.plants != null:
		var t := session.server_seconds()
		for plant in session.plants.within(origin, ab.reach + 2.0):
			var pdef: FloraDef = plant["def"]
			var at: Vector3 = plant["position"] + Vector3.UP * 0.5 * float(plant["scale"])
			if not AbilityRules.in_cone(ab, origin, dir, at, 0.6 * float(plant["scale"])):
				continue
			if ab.plant_effect == &"burn" and session.harvest.can_eat(plant["key"], pdef, t):
				session.harvest.strip(plant["key"], pdef, t)
				_count("plants_burnt")
			elif ab.plant_effect == &"water" and session.harvest.regrow(plant["key"]):
				_count("plants_watered")
	# Fire catches where the breath hits the ground and on plants in it.
	session.fires.breath(d, ab, origin, dir)
	# Its ground patch (frost, ice, wet ground) where it meets land or water;
	# water there also waters a farm plot that needs it.
	var surface := session.patches.breath(d, ab, origin, dir)
	if ab.plant_effect == &"water" and not surface.is_empty() and not bool(surface[1]) and water_plot(surface[0]):
		hit.append("plot")
	return hit


## Water lands on the ground at `at` (server): the farm plot there is
## watered when it needs it (a farmer's job done). True when it was.
func water_plot(at: Vector3) -> bool:
	var fw := session.fauna.farm_work
	if fw == null:
		return false
	var found := fw.plot_at(at, session.world.shape.height_at(at.x, at.z), 1.5)
	if found.is_empty():
		return false
	var w := fw.work_of(found[0])
	var i := int(found[1])
	if FieldRules.job_of(w.plots[i]) != FieldRules.WATER:
		return false
	w.work(i, FieldRules.WATER, ProduceRules.hours_of(session.world.clock), false)
	_count("plots_watered")
	return true


## An ability's effect on an animal (server): the effect, and it runs.
func _affect_creature(c: Creature, ab: AbilityDef, from: Vector3, dir: Vector3, net_id: int, dealt: float) -> void:
	c.effects.apply(ab, from, dir, -net_id, dealt)
	c.scared = maxf(c.scared, maxf(ab.effect_seconds, 2.0))
	c.think_in = minf(c.think_in, 0.0)


## An ability's effect on another dragon (server). An NPC dragon keeps all
## of it here (its record). A player's: burning stays here; slow and push
## go to the machine that moves it.
func _affect_dragon(d: Dragon, ab: AbilityDef, from: Vector3, dir: Vector3, attacker: Dragon) -> void:
	if WetRules.ability_wets(ab):
		var wetted: NetPlayer = session.players.get(d.owner_peer)
		if wetted != null and wetted.dragon == d:
			wetted.effects.soak(WetRules.WET_SECONDS)
	if ab.effect == &"none":
		return
	var power := session.combat.dealt_ratio(attacker, d)
	var npc := session.npc_of(d)
	if npc != null:
		npc.effects.apply(ab, from, dir, -attacker.net_id, power)
		return
	var target: NetPlayer = session.players.get(d.owner_peer)
	if target == null:
		return
	if ab.effect == &"burn":
		target.effects.apply(ab, from, dir, -attacker.net_id, power)
	elif d.simulated:
		d.effects.apply(ab, from, dir)
	elif _connected():
		ability_hit.rpc_id(target.peer_id, String(ab.id), from, dir)


## An ability's effect on a human player (server): burning only (slow and
## push are not applied to a human body yet).
func _affect_human(h: HumanBody, ab: AbilityDef, from: Vector3, dir: Vector3, attacker: Dragon) -> void:
	var target: NetPlayer = session.players.get(h.owner_peer)
	if target != null and WetRules.ability_wets(ab):
		target.effects.soak(WetRules.WET_SECONDS)
	if ab.effect != &"burn":
		return
	if target != null:
		target.effects.apply(ab, from, dir, -attacker.net_id,
				CombatRules.dealt_ratio(attacker.owner_peer != 0, true, session.settings.effective()))


## Burning on a player's body (server).
func _burn(player: NetPlayer, ratios: WorldSettings, dt: float) -> void:
	var b := player.body
	if b.vitals.dead:
		player.effects.clear()
		return
	if (session.tick + player.peer_id) % WetRules.CHECK_TICKS == 0:
		_wet(player)
	var burnt := player.effects.step(dt)
	if burnt > 0.0:
		b.vitals.damage(burnt, ratios)


## Looks at what wets or dries a player's body (server, every
## WetRules.CHECK_TICKS): swimming, a dousing or burning patch, rain.
func _wet(player: NetPlayer) -> void:
	var b := player.body
	var at := b.global_position + Vector3.UP * 0.3
	var douse := false
	var burning := false
	var world := session.world
	if world != null and world.patches != null and not world.patches.patches.is_empty():
		for spot: PatchSpot in world.patches.at(at, PatchField.SLACK):
			douse = douse or spot.def.douses
			burning = burning or spot.def.burns
	var swimming := false
	var motion: Variant = b.get("motion")
	if motion != null:
		swimming = motion.mode == DragonMode.SWIM
	var rain := 0.0 if swimming or douse or burning else WetRules.rain_at(world, at)
	match WetRules.source(swimming, douse, burning, rain):
		1:
			player.effects.soak(WetRules.WET_SECONDS)
		-1:
			player.effects.dry()


func _count(what: String) -> void:
	stats[what] = int(stats.get(what, 0)) + 1


## A player's dragon shoots its projectile ability (server). Returns what
## happened, for tests. `aim`: the look of the press (yaw, pitch, first
## person 0/1), from a client; INF: the dragon's own.
func shoot(peer: int, aim: Vector3 = Vector3.INF) -> String:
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
		if aim.is_finite():
			d.input.look_yaw = aim.x
			d.input.look_pitch = aim.y
			d.input.first_person = aim.z > 0.5
		_fire(d)
		result = "shot"
	player.last_shot = result
	return result


## An NPC dragon shoots its projectile ability where its head points
## (server): the players' cost and cooldown. Returns what happened.
func npc_shoot(npc: NpcDragon) -> String:
	var d := npc.dragon
	var ab := d.ability
	if d.vitals.dead or ab == null or ab.is_breath():
		return "cannot"
	if session.tick < npc.ability_ready_tick:
		return "too fast"
	if not AbilityRules.can_shoot(ab, d.vitals.energy.value, 1.0):
		return "no energy"
	npc.ability_ready_tick = session.tick + AbilityRules.cooldown_ticks(ab, Engine.physics_ticks_per_second)
	d.vitals.energy.add(-ab.energy_per_use)
	npc.shots += 1
	d.bite_anim = Dragon.BITE_ANIM
	_fire(d)
	return "shot"


## Launches `d`'s projectile from its mouth, and tells clients: a player's
## to come down on the spot its crosshair shows (AimRules.shot_direction),
## an NPC's where its head points.
func _fire(d: Dragon) -> Projectile:
	var ab := d.ability
	var origin := AbilityRules.mouth(d.def, d.global_position, d.motion.yaw)
	var dir := AbilityRules.aim(d.motion.yaw, d.input.look_yaw, d.input.look_pitch)
	if d.owner_peer != 0:
		var spot := crosshair_spot(d)
		dir = AimRules.shot_direction(ab, d.motion.yaw, origin, spot[0], d.motion.velocity, spot[1] as bool)
	var p := _launch(_next_projectile, ab, d.net_id, 0, origin, AbilityRules.launch_velocity(ab, dir, d.motion.velocity))
	_next_projectile += 1
	_send_fired(p)
	return p


## A shot no dragon fired (server): an archer's arrow, a catapult's stone
## (`creature_id`, the shooter), or the console's (0). It hurts only
## dragons. The aim is the caller's (`velocity`).
func fire_from(ab: AbilityDef, origin: Vector3, velocity: Vector3, creature_id: int = 0, human_player := 0, damage := -1.0) -> Projectile:
	var p := _launch(_next_projectile, ab, human_player, creature_id, origin, velocity)
	_next_projectile += 1
	p.human_shooter = human_player != 0
	p.damage = damage
	if creature_id != 0 and session.fauna.sim != null:
		var c := session.fauna.sim.get_creature(creature_id)
		if c != null:
			p.castle = c.castle
	_count("player_shots" if p.human_shooter else "human_shots")
	_send_fired(p)
	return p


## Tells clients a shot was launched: a dragon's to every one, another's to
## those near it.
func _send_fired(p: Projectile) -> void:
	for peer in _peers_for(p):
		projectile_fired.rpc_id(peer, p.id, String(p.ability.id), p.owner_id, p.creature_id, p.position, p.velocity)


## The client peers to tell about shot `p` (server).
func _peers_for(p: Projectile) -> Array[int]:
	var out: Array[int] = []
	if session.config.mode == NetConfig.Mode.SINGLEPLAYER or not _connected():
		return out
	var own := session.multiplayer.get_unique_id()
	var near := {}
	for player: NetPlayer in session.players.values():
		if player.peer_id != own:
			near[player.peer_id] = player.body.global_position
	return AbilityRules.shot_peers(p.position, near, p.by_dragon(), SHOT_SEND_RANGE)


# --- Any machine --------------------------------------------------------------

## Where `d`'s breath leaves and goes: [mouth, unit direction]. A player's
## goes toward the spot its crosshair shows (crosshair_spot), held to the
## head's reach; an NPC's where its head points.
func aim_of(d: Dragon) -> Array[Vector3]:
	var origin := AbilityRules.mouth(d.def, d.global_position, d.motion.yaw)
	if d.owner_peer == 0:
		return [origin, AbilityRules.aim(d.motion.yaw, d.input.look_yaw, d.input.look_pitch)]
	var spot := crosshair_spot(d)
	return [origin, AimRules.toward(d.motion.yaw, origin, spot[0])]


## What a player's crosshair shows: [point, whether it is on something (the
## ground or a body; false: AimRules.FAR along the ray into the sky)]. The
## ray (Dragon.aim_ray) meets the terrain, the sea or the first body it passes
## through; the dragon itself, what it carries, and a body round the ray's
## start (one pressed against it) do not count.
func crosshair_spot(d: Dragon) -> Array:
	var ray := d.aim_ray()
	var hit := INF
	if d.is_inside_tree():
		var query := PhysicsRayQueryParameters3D.create(ray[0], ray[0] + ray[1] * AimRules.FAR, 1 << (Dragon.LAYER_TERRAIN - 1))
		var found := d.get_world_3d().direct_space_state.intersect_ray(query)
		if not found.is_empty():
			hit = ray[0].distance_to(found["position"])
		elif _world != null:
			# Past the terrain's collision (near the viewers only): the
			# terrain's shape.
			hit = AimRules.terrain_hit(ray, AimRules.FAR, _world.terrain_sdf)
	# The sea's surface stops it too (frost on the water, not the seabed).
	hit = minf(hit, AimRules.water_hit(ray, TerrainShape.SEA_LEVEL))
	# So do forest trunks (they are not in the physics world).
	var trees := _trees()
	if trees != null:
		hit = minf(hit, trees.trunk_hit(ray, minf(hit, AimRules.TRUNK_REACH)))
	var c := session.targeting.candidates(d)
	var centres: PackedVector3Array = c["centres"]
	var radii: PackedFloat32Array = c["radii"]
	var carry := d.carry_point()
	for i in centres.size():
		if centres[i].distance_to(carry) < radii[i] + 0.5 and c["kinds"][i] == Targeting.CREATURE:
			continue  # in its mouth
		if centres[i].distance_to(ray[0]) <= radii[i]:
			continue
		hit = minf(hit, AimRules.ball_hit(ray, centres[i], radii[i]))
	return [AimRules.point(ray, hit), hit < INF]

func _launch(id: int, ab: AbilityDef, owner_id: int, creature_id: int, pos: Vector3, vel: Vector3) -> Projectile:
	var p := Projectile.new()
	p.id = id
	p.ability = ab
	p.owner_id = owner_id
	p.creature_id = creature_id
	p.position = pos
	p.velocity = vel
	projectiles[id] = p
	session.play_local(ab.sound, pos)
	return p


## Moves every shot one tick; a shot that reaches the ground lands there.
func _fly(dt: float) -> void:
	if projectiles.is_empty() or _world == null:
		return
	var sdf := _world.terrain_sdf
	var server := session.is_server()
	for p: Projectile in projectiles.values():
		if p.done:
			continue
		var step := AbilityRules.projectile_step(p.ability, p.position, p.velocity, dt)
		p.age += dt
		if float(sdf.call(step[0])) < 0.0:
			p.position = AbilityRules.landing_point(p.position, step[0], sdf)
			p.landed = true
			p.done = true
			if server:
				last_landing = p.position
				landings += 1
				_impact(p, true)
		elif server and (_shot_touches(p, step[0]) or session.castle_walls.stops_shot(step[0], p.castle) != null \
				or session.farm_buildings.stops_shot(step[0]) != null or _meets_trunk(p, step[0])):
			p.position = step[0]
			p.landed = true
			p.done = true
			_impact(p, false)
		else:
			p.position = step[0]
			p.velocity = step[1]
			p.done = p.age >= p.ability.max_flight
	for id: int in projectiles.keys():
		var p: Projectile = projectiles[id]
		if p.done:
			if p.landed:
				session.play_local(p.ability.hit_sound, p.position)
			if view != null:
				view.projectile_ended(p)
			projectiles.erase(id)


## Whether a dragon's shot flying from where it is to `to` meets a forest
## trunk (server). Others' shots pass through the forest as before.
func _meets_trunk(p: Projectile, to: Vector3) -> bool:
	var trees := _trees()
	if trees == null or not p.by_dragon():
		return false
	var span := to - p.position
	var length := span.length()
	if length < 0.0001:
		return false
	return trees.trunk_hit([p.position, span / length] as Array[Vector3], length) < INF


## The climbable trees' finder (CombatService.trees), or null.
func _trees() -> FloraFinder:
	if session.combat == null:
		return null
	return session.combat.trees


## Whether a shot at `at` touches an animal or a dragon other than the one
## that shot it (server). A shot no dragon fired touches only dragons.
func _shot_touches(p: Projectile, at: Vector3) -> bool:
	if p.hits_animals() and session.fauna.sim != null:
		for c: Creature in session.fauna.sim.creatures.values():
			if p.human_shooter and WeaponService.is_friend(c):
				continue
			if c.state != Creature.State.HELD and AbilityRules.shot_hits(p.ability, at, CombatRules.centre(c), CombatRules.radius(c)):
				return true
	for d in _shot_targets(p):
		if AbilityRules.shot_hits(p.ability, at, CombatRules.dragon_centre(d.def, d.global_position), CombatRules.dragon_radius(d.def)):
			return true
	for h in _shot_humans(p):
		if AbilityRules.shot_hits(p.ability, at, h.hit_centre(), h.hit_radius()):
			return true
	return false


## The human players a shot can hit (server): a dragon's shot, those its
## shooter may hurt. Castle archers', catapults' and human players' shots
## never hit a human player.
func _shot_humans(p: Projectile) -> Array[HumanBody]:
	if not p.by_dragon():
		return [] as Array[HumanBody]
	var shooter: Dragon = session.dragons.get(p.owner_id)
	return session.combat.human_targets(shooter) if shooter != null else ([] as Array[HumanBody])


## The dragons a shot can hit (server): those its shooter may hurt; every
## live one for a shot no dragon fired.
func _shot_targets(p: Projectile) -> Array[Dragon]:
	if p.human_shooter:
		var human: PlayerBody = session.bodies.get(p.owner_id)
		return session.combat.body_targets(human) if human != null else ([] as Array[Dragon])
	if not p.by_dragon():
		var all: Array[Dragon] = []
		for d: Dragon in session.dragons.values():
			if not d.vitals.dead:
				all.append(d)
		return all
	var shooter: Dragon = session.dragons.get(p.owner_id)
	return session.combat.dragon_targets(shooter) if shooter != null else ([] as Array[Dragon])


## A shot came down at `p.position` (server): damage to everything in the
## splash (not the shooter; only dragons for a shot no dragon fired), a
## crater if a dragon's shot hit the ground, and clients told.
func _impact(p: Projectile, ground: bool) -> void:
	var ab := p.ability
	var ratios := session.settings.effective()
	var shot_by: PlayerBody = session.dragons.get(p.owner_id)
	if shot_by == null:
		shot_by = session.bodies.get(p.owner_id)
	var base := p.damage if p.damage >= 0.0 else ab.damage
	# World ratios are about players: an NPC's shot hurts animals as it is.
	var dmg := base * (1.0 if shot_by != null and shot_by.owner_peer == 0 else ratios.damage_dealt)
	var hit := PackedStringArray()
	# A shot's effect (Phase 31: magma burns, mud and crystal slow) on what it hits.
	var effect := ab.effect != &"none"
	var dir := p.velocity.normalized() if p.velocity.length_squared() > 0.0001 else Vector3.DOWN
	var by_dragon := shot_by as Dragon
	if p.hits_animals() and session.fauna.sim != null and dmg > 0.0:
		for c: Creature in session.fauna.sim.creatures.values():
			if p.human_shooter and WeaponService.is_friend(c):
				continue
			if c.state == Creature.State.HELD or not AbilityRules.in_splash(ab, p.position, CombatRules.centre(c), CombatRules.radius(c), not ground):
				continue
			hit.append(String(c.def.id))
			c.effects.hit_from = p.position
			c.scared = maxf(c.scared, 2.0)
			session.fauna.damage(c.id, dmg, -p.owner_id, true, p.position)
			if effect and c.is_alive():
				_affect_creature(c, ab, p.position, dir, p.owner_id, 1.0)
	for d in _shot_targets(p):
		if not AbilityRules.in_splash(ab, p.position, CombatRules.dragon_centre(d.def, d.global_position), CombatRules.dragon_radius(d.def), not ground):
			continue
		hit.append(d.player_name)
		session.combat.hurt_by(d, base, shot_by)
		if effect and by_dragon != null and not d.vitals.dead:
			_affect_dragon(d, ab, p.position, dir, by_dragon)
		if p.creature_id != 0 and session.fauna.sim != null:
			session.fauna.sim.dragon_attacked(p.creature_id)
			if session.orders != null:
				session.orders.note_hurt(d.net_id, HostileRules.creature_key(p.creature_id))
	for h in _shot_humans(p):
		if not AbilityRules.in_splash(ab, p.position, h.hit_centre(), h.hit_radius(), not ground):
			continue
		hit.append(h.player_name)
		session.combat.hurt_body(h, base, p.position, shot_by)
		if effect and by_dragon != null:
			_affect_human(h, ab, p.position, dir, by_dragon)
		var by := _player_of(p.owner_id)
		if by != null:
			by.human_hits += 1
	# Castle stone in the splash (and the segment it flew into).
	if session.castle_walls.shot(ab, p.position, dmg if p.hits_animals() else base, p.owner_id, p.castle) > 0:
		hit.append("castle")
		_count("stone_hits")
	# Farm timber in the splash.
	if session.farm_buildings.shot(ab, p.position, dmg if p.hits_animals() else base) > 0:
		hit.append("farm")
		_count("wood_hits")
	if not hit.is_empty():
		_count("player_shot_hits" if p.human_shooter else "shot_hits" if p.by_dragon() else "human_hits")
		var shooter := _player_of(p.owner_id)
		if shooter != null:
			shooter.ability_hits += 1
			shooter.last_ability_hit = ", ".join(hit)
	if ab.plant_effect == &"water" and session.fires.douse(p.position, maxf(ab.splash_radius, 1.0) + 2.0) > 0:
		_count("fires_doused")
	if p.by_dragon():
		session.patches.shot_landed(ab, p.position, ground, p.owner_id)
		if ab.strikes > 0.0 and ground:
			session.fires.strike(p.position, ab.strikes, p.owner_id)
		if ab.plant_effect == &"knock":
			var fell := session.fires.knock(p.position, maxf(ab.splash_radius, 1.0))
			if fell > 0:
				stats["plants_knocked"] = int(stats.get("plants_knocked", 0)) + fell
	if ground and AbilityRules.makes_crater(ab, p.by_dragon()):
		var op := DigOp.remove_sphere(p.position, ab.crater_radius)
		if DigRules.above_floor(op):
			session.dig_at(op)
			_count("craters")
	for peer in _peers_for(p):
		projectile_hit.rpc_id(peer, p.id, p.position)


func _player_of(net_id: int) -> NetPlayer:
	for player: NetPlayer in session.players.values():
		if player.body.net_id == net_id:
			return player
	return null


func _connected() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


@rpc("any_peer", "call_remote", "reliable")
func request_shoot(look_yaw: float, look_pitch: float, first_person: bool) -> void:
	if session.is_server():
		shoot(multiplayer.get_remote_sender_id(), Vector3(look_yaw, look_pitch, 1.0 if first_person else 0.0))


## Client: the server shot a projectile; fly the same arc for the picture.
@rpc("authority", "call_remote", "reliable")
func projectile_fired(id: int, ability_id: String, owner_id: int, creature_id: int, pos: Vector3, vel: Vector3) -> void:
	var ab := AbilityDef.load_by_id(StringName(ability_id))
	if ab != null:
		_launch(id, ab, owner_id, creature_id, pos, vel)


## Client: a shot the server flies came down here (on an animal or a dragon
## the replay cannot know about); stop the replay there.
@rpc("authority", "call_remote", "reliable")
func projectile_hit(id: int, pos: Vector3) -> void:
	var p: Projectile = projectiles.get(id)
	if p == null or p.done:
		return
	p.position = pos
	p.landed = true
	p.done = true


## The machine that moves this dragon: another dragon's ability slowed or
## pushed it.
@rpc("authority", "call_remote", "reliable")
func ability_hit(ability_id: String, from: Vector3, dir: Vector3) -> void:
	var ab := AbilityDef.load_by_id(StringName(ability_id))
	var d := session.local_dragon
	if ab != null and d != null and not d.vitals.dead:
		d.effects.apply(ab, from, dir)

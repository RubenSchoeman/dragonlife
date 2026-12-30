class_name CombatService
extends Node
## Bites, claw strikes, tail sweeps, gripping and carrying, at /root/Main/Session/Combat
## on every machine. The player's own machine notices the key presses
## (Dragon.bite_pressed / claw_pressed) and asks the server; the server
## decides what is hit, grabbed and dropped (CombatRules) and moves carried
## things with their carrier. Bites and claws reach animals and other
## dragons; every hurt done to a dragon goes through `hurt_dragon`. Clinging to trees is decided by the dragon
## itself (Dragon._try_cling). See docs/design/fauna.md.

## Food or a corpse lying in a mouth's reach can be picked up (m).
const PICKUP_REACH := 2.5
## Seconds after a grab during which a released grip does not drop
## (remote dragons' states arrive a little late).
const GRIP_GRACE := 0.5
## A held fish dropped in water shallower than this dies.
const FISH_DROP_WATER := 2.0
## Seconds between hit sounds on one target (a breath hits every few ticks).
const HIT_SOUND_EVERY := 0.25
## Things knocked off plants by claw strikes (server; tests, console).
var things_knocked := 0
## Hits a human player blocked (server; tests).
var blocked := 0

var session: Session
## Every machine: finds tree trunks to cling to (created with the world).
var trees: FloraFinder
## Server: finds plants a claw strike knocks dry grass or sticks off.
var givers: FloraFinder
var _ground: WorldCreatureTerrain
## Server: things let go of in the air, falling.
var falls: Falls


func _init(p_session: Session = null) -> void:
	session = p_session


## Called by the Session once the world exists.
func start(world: World) -> void:
	trees = FloraFinder.climbable(world.shape, world.biomes, world.flora, world.edits.edit_log)
	givers = FloraFinder.new(world.shape, world.biomes, world.flora, func(f: FloraDef) -> bool: return f.gives != &"", world.edits.edit_log)
	trees.castles = world.castle_sites()
	givers.castles = world.castle_sites()
	trees.trees = world.ancient_trees()
	givers.trees = world.ancient_trees()
	trees.farms = world.farm_sites()
	givers.farms = world.farm_sites()
	trees.roads = world.road_net()
	givers.roads = world.road_net()
	_ground = WorldCreatureTerrain.new(world)
	falls = Falls.new(session, _ground)


## The player's own dragon: give it the means to decide on clinging.
func attach(d: Dragon) -> void:
	d.find_trunk = func(point: Vector3, reach: float) -> Dictionary: return trees.nearest_trunk(point, reach)
	d.has_bite_target = func() -> bool: return _something_to_bite(d)
	d.climbs = true


## Every physics tick, after the dragons moved (all machines).
func tick() -> void:
	var d := session.local_dragon
	if d != null:
		if d.bite_pressed:
			if session.is_server():
				bite(session.multiplayer.get_unique_id())
			elif _connected():
				request_bite.rpc_id(1)
		if d.claw_pressed:
			if session.is_server():
				claw(session.multiplayer.get_unique_id())
			elif _connected():
				request_claw.rpc_id(1)
		if d.tail_pressed:
			if session.is_server():
				tail(session.multiplayer.get_unique_id())
			elif _connected():
				request_tail.rpc_id(1)
		if d.sleep_pressed:
			if session.is_server():
				toggle_sleep(session.multiplayer.get_unique_id())
			elif _connected():
				request_sleep.rpc_id(1)
		if d.gust_pressed:
			if session.is_server():
				gust(session.multiplayer.get_unique_id())
			elif _connected():
				request_gust.rpc_id(1)
		d.motion.load = CombatRules.load_share(d.def, _carried_mass(d))
	if session.is_server():
		for player: NetPlayer in session.players.values():
			_update_grip(player, 1.0 / Engine.physics_ticks_per_second)
		if falls != null:
			falls.tick(1.0 / Engine.physics_ticks_per_second)


# --- Server -------------------------------------------------------------------

## Living dragons `d` may hurt (server): every other one, unless the rules
## say it cannot (PvP off, a mother and her own young).
func dragon_targets(d: Dragon) -> Array[Dragon]:
	var out: Array[Dragon] = []
	for other: Dragon in session.dragons.values():
		if other != d and not other.vitals.dead and can_hurt(d, other):
			out.append(other)
	return out


func can_hurt(attacker: Dragon, target: Dragon) -> bool:
	var both_players := attacker.owner_peer != 0 and target.owner_peer != 0
	var family := session.nesting.same_family(attacker.player_name, target.player_name) if both_players \
			else _is_family(target, attacker) or _is_family(attacker, target)
	return CombatRules.can_hurt(attacker.owner_peer != 0, target.owner_peer != 0, family, session.settings.pvp)


## Whether `npc_dragon` is an NPC dragon that counts `other` as its own
## (a mother and the players' young of her species; a mate or a young
## dragon of a player's nest and that player, or the other of its pair;
## the mate and the young of one player's nest among themselves).
func _is_family(npc_dragon: Dragon, other: Dragon) -> bool:
	var npc := session.npc_of(npc_dragon)
	if npc == null:
		return false
	if other.owner_peer == 0:
		var o := session.npc_of(other)
		return o != null and npc.mate_of != "" and npc.mate_of == o.mate_of
	return (npc.family != &"" and npc.family == other.species.id) or session.nesting.same_family(npc.mate_of, other.player_name)


## What `attacker`'s damage to `target` is multiplied by on its side.
func dealt_ratio(attacker: Dragon, target: Dragon) -> float:
	return CombatRules.dealt_ratio(attacker.owner_peer != 0, target.owner_peer != 0, session.settings.effective())


## Hurts a dragon (server). `amount`: the plain damage of the bite, claw or
## ability; `attacker`: the dragon that did it (null = an animal or the
## world), whose ratios are applied here. Returns the health lost.
func hurt_dragon(target: Dragon, amount: float, attacker: Dragon = null) -> float:
	if target.vitals.dead:
		return 0.0
	if attacker == null:
		var hurt := apply_damage(target, amount)
		_cue_hit(target, hurt)
		return hurt
	if not can_hurt(attacker, target):
		return 0.0
	var lost := apply_damage(target, amount * dealt_ratio(attacker, target), attacker.net_id)
	_cue_hit(target, lost)
	if session.orders != null:
		session.orders.note_blow(target, attacker)
	if target.vitals.dead and lost > 0.0:
		# An NPC dragon's kills are counted on its record, however it struck.
		var by := session.npc_of(attacker)
		if by != null:
			by.kills += 1
		elif attacker.owner_peer != 0:
			session.give_xp_to_body(attacker.net_id, LevelRules.dragon_kill_xp(target.stage.size), "killed a %s dragon" % target.species.id)
	return lost


## Hurts a player body that is no dragon (a human player) (server).
## `from`: where the blow came from (a human blocking toward it takes
## less: WeaponRules.block_factor). `attacker`: the dragon that did it
## (null = an animal or the world): the rules for whom it may hurt and its
## ratios apply, and a kill gives it XP. Mounted, most of it falls on the
## horse. Returns the health lost.
func hurt_body(target: PlayerBody, amount: float, from: Vector3 = Vector3.INF, attacker: PlayerBody = null) -> float:
	if target is Dragon:
		return hurt_by(target as Dragon, amount, attacker) if attacker != null else hurt_dragon(target as Dragon, amount)
	if target.vitals.dead:
		return 0.0
	var ratios := session.settings.effective()
	if attacker != null:
		if not CombatRules.can_hurt(attacker.owner_peer != 0, target.owner_peer != 0, false, session.settings.pvp):
			return 0.0
		amount *= CombatRules.dealt_ratio(attacker.owner_peer != 0, target.owner_peer != 0, ratios)
	var h := target as HumanBody
	if h != null and from != Vector3.INF:
		var w := h.hand.weapon()
		var factor := WeaponRules.block_factor(w, h.hand.blocking, Vector3(-sin(h.motion.yaw), 0.0, -cos(h.motion.yaw)), from - h.global_position)
		if factor < 1.0 and h.vitals.can_spend_stamina(w.block_stamina, ratios):
			h.vitals.spend_stamina(w.block_stamina, ratios)
			amount *= factor
			blocked += 1
	if h != null and h.is_mounted():
		# Most of it falls on the horse (killed: the rider is thrown).
		var shares := RideRules.split(amount)
		amount = shares[1]
		var player: NetPlayer = session.players.get(h.owner_peer)
		if player != null:
			session.rides.hurt_horse(player, shares[0] * ratios.damage_taken, -attacker.net_id if attacker != null else 0)
	var lost := target.vitals.damage(amount, ratios)
	_cue_hit(target, lost)
	if session.orders != null:
		session.orders.note_blow(target, attacker)
	if lost > 0.0 and target.vitals.dead and attacker != null:
		var npc := session.npc_of(attacker as Dragon) if attacker is Dragon else null
		if npc != null:
			npc.kills += 1
		elif attacker.owner_peer != 0 and h != null:
			session.give_xp_to_body(attacker.net_id, LevelRules.human_player_kill_xp(HumanDef.by_id(h.def.look)), "killed %s" % target.player_name)
	return lost


## Living human players `d` may hurt (server): every one for an NPC or
## wild dragon; for a player's dragon only while `pvp` is on.
func human_targets(d: Dragon) -> Array[HumanBody]:
	var out: Array[HumanBody] = []
	if not CombatRules.can_hurt(d.owner_peer != 0, true, false, session.settings.pvp):
		return out
	for b: PlayerBody in session.bodies.values():
		var h := b as HumanBody
		if h != null and not h.vitals.dead and h.owner_peer != 0:
			out.append(h)
	return out


## Hurts a dragon by any body (server): a dragon's blow as `hurt_dragon`;
## a human player's by the rules for a player (no family; `pvp` between
## players; its `damage_dealt`). Returns the health lost.
func hurt_by(target: Dragon, amount: float, attacker: PlayerBody) -> float:
	if attacker == null or attacker is Dragon:
		return hurt_dragon(target, amount, attacker as Dragon)
	if target.vitals.dead or not _body_may_hurt(attacker, target):
		return 0.0
	if session.fauna.sim != null:
		# The dragons' allies (the big cats) go for a human player who hurt one.
		session.fauna.sim.dragon_attacked(-attacker.net_id)
	var ratios := session.settings.effective()
	var lost := apply_damage(target, amount * CombatRules.dealt_ratio(attacker.owner_peer != 0, target.owner_peer != 0, ratios), attacker.net_id)
	_cue_hit(target, lost)
	if session.orders != null:
		session.orders.note_blow(target, attacker)
	if target.vitals.dead and lost > 0.0 and attacker.owner_peer != 0:
		session.give_xp_to_body(attacker.net_id, LevelRules.dragon_kill_xp(target.stage.size), "killed a %s dragon" % target.species.id)
	return lost


## Living dragons a body that is no dragon (a human player) may hurt (server).
func body_targets(attacker: PlayerBody) -> Array[Dragon]:
	if attacker is Dragon:
		return dragon_targets(attacker as Dragon)
	var out: Array[Dragon] = []
	for d: Dragon in session.dragons.values():
		if not d.vitals.dead and _body_may_hurt(attacker, d):
			out.append(d)
	return out


func _body_may_hurt(attacker: PlayerBody, target: Dragon) -> bool:
	return CombatRules.can_hurt(attacker.owner_peer != 0, target.owner_peer != 0, false, session.settings.pvp)


## The sound of a blow landing on `target` and its grunt (server). Its
## owner hears its own grunt from its health (DragonSounds.hear_health); a
## dying dragon's groan comes from its state.
func _cue_hit(target: PlayerBody, lost: float) -> void:
	if lost <= 0.0:
		return
	var at := target.hit_centre()
	var size := target.body_size()
	session.blood("d%d" % target.net_id, at, lost, size)
	session.cue_gated("hit d%d" % target.net_id, HIT_SOUND_EVERY, &"hit", at, clampf(0.4 + lost / 25.0, 0.4, 1.0), size)
	if not target.is_dead():
		session.cue_gated("grunt d%d" % target.net_id, DragonSoundCues.HURT_EVERY, DragonSoundCues.HURT, at,
				clampf(0.4 + lost / 30.0, 0.4, 1.0), size, target.owner_peer)


## Takes health from a dragon (server): `amount` already carries the
## attacker's ratios (burning does). A player's dragon takes it times the
## world's `damage_taken`; an NPC dragon as it is, and remembers who did it.
func apply_damage(target: Dragon, amount: float, attacker_id: int = 0) -> float:
	var npc := session.npc_of(target)
	if npc != null:
		return npc.hurt(amount, attacker_id)
	return target.vitals.damage(amount, session.settings.effective())


## A player's dragon bites (server). Returns what happened, for tests.
func bite(peer: int) -> String:
	var player: NetPlayer = session.players.get(peer)
	if player == null:
		return "no such player"
	var d := player.dragon
	var ratios := session.settings.effective()
	var result := ""
	if d.vitals.dead:
		result = "dead"
	elif d.is_egg():
		result = "an egg"
	elif session.tick < player.bite_ready_tick:
		result = "too fast"
	elif not d.vitals.can_spend_stamina(d.def.bite_stamina, ratios):
		result = "too tired"
	else:
		player.bite_ready_tick = session.tick + CombatRules.cooldown_ticks(d.def.bite_cooldown, Engine.physics_ticks_per_second)
		d.vitals.spend_stamina(d.def.bite_stamina, ratios)
		player.bites += 1
		result = _bite_something(player, ratios)
	player.last_bite = result
	return result


func _bite_something(player: NetPlayer, ratios: WorldSettings) -> String:
	var d := player.dragon
	var mouth := d.mouth()
	var slack := 0.0 if d.simulated else CombatRules.REMOTE_SLACK
	# Of everything in reach of the teeth, what lies nearest the aim dot.
	var ray := d.aim_ray()
	var best: Object = null
	var best_gap := INF
	var best_radius := INF
	for c in _creatures_in_reach(d, mouth, slack):
		var r := CombatRules.radius(c)
		var gap := CombatRules.aim_gap(ray, CombatRules.centre(c), r)
		if CombatRules.aim_better(gap, r, best_gap, best_radius):
			best_gap = gap
			best_radius = r
			best = c
	for other in dragon_targets(d):
		if _bite_gap(d, mouth, other) <= d.def.bite_reach + slack:
			var r := CombatRules.dragon_radius(other.def)
			var gap := CombatRules.aim_gap(ray, CombatRules.dragon_centre(other.def, other.global_position), r)
			if CombatRules.aim_better(gap, r, best_gap, best_radius):
				best_gap = gap
				best_radius = r
				best = other
	for h in human_targets(d):
		if _human_gap(d, mouth, h) <= d.def.bite_reach + slack:
			var gap := CombatRules.aim_gap(ray, h.hit_centre(), h.hit_radius())
			if CombatRules.aim_better(gap, h.hit_radius(), best_gap, best_radius):
				best_gap = gap
				best_radius = h.hit_radius()
				best = h
	# (A loose part against a dead body ties with it at gap 0: the smaller wins.)
	for item in _items_in_reach(mouth, slack):
		var gap := CombatRules.aim_gap(ray, item.position, item.reach_extra())
		if CombatRules.aim_better(gap, item.reach_extra(), best_gap, best_radius):
			best_gap = gap
			best_radius = item.reach_extra()
			best = item
	if best is HumanBody:
		var man := best as HumanBody
		# A human player is not held.
		session.impact(d, man, hurt_body(man, d.def.bite_damage, d.global_position, d), AttackPose.Kind.BITE)
		player.human_hits += 1
		return "%s %s" % ["killed" if man.vitals.dead else "bit", man.player_name]
	if best is Dragon:
		var foe := best as Dragon
		# Another dragon is not held.
		session.impact(d, foe, hurt_dragon(foe, d.def.bite_damage, d), AttackPose.Kind.BITE)
		player.dragon_hits += 1
		return "%s %s" % ["killed" if foe.vitals.dead else "bit", foe.player_name]
	var target := best as Creature
	if target != null:
		var fauna := session.fauna
		var killed := _hit_animal(d, target, d.def.bite_damage * ratios.damage_dealt, AttackPose.Kind.BITE)
		if killed:
			var corpse := fauna.last_corpse
			if corpse != null and _grab_item(player, corpse):
				return "killed %s, carrying it" % target.def.id
			return "killed %s" % target.def.id
		if _nothing_carried(player) and CombatRules.can_carry(d.def, target.def.mass_for(target.scale)):
			target.state = Creature.State.HELD
			CatClimb.leave(target)
			target.tree_goal = {}
			target.held_by = d.net_id
			target.speed = 0.0
			player.held_creature = target.id
			player.grip_grace_tick = session.tick + roundi(GRIP_GRACE * Engine.physics_ticks_per_second)
			return "bit %s, holding it" % target.def.id
		return "bit %s" % target.def.id
	var item := best as FoodItem
	if item != null:
		if item.dragon_type != &"" and _nothing_carried(player):
			var torn := _tear_part(player, item, mouth)
			if torn != "":
				return torn
		if _grab_item(player, item):
			return "picked up %s" % item.label()
		return "too heavy"
	return "nothing"


## Tears a part off the dead dragon `body` into the player's mouth
## (server): the kind that sits nearest its teeth (PartRules.part_at).
## Returns what happened, or "" when the body has none left.
func _tear_part(player: NetPlayer, body: FoodItem, mouth: Vector3) -> String:
	var d := player.dragon
	var species := DragonDef.load_by_id(body.dragon_type)
	var id := PartRules.part_at(species, body.parts, body.position, body.facing(), body.scale, mouth)
	if id == &"":
		return ""
	var part := PartDef.load_by_id(id)
	if not CombatRules.can_carry(d.def, PartRules.mass(part, body.scale)):
		return "too heavy"
	body.parts[id] = int(body.parts[id]) - 1
	body.version += 1
	var loose := session.make_part(part, species, d.carry_point(), body.scale, d.motion.yaw)
	_grab_item(player, loose)
	player.parts_torn += 1
	return "tore off %s" % loose.label()


## `d` bites or claws (`strike`, AttackPose.Kind) the animal `c` for
## `amount` (server); its impact is shown. Returns whether it was killed.
func _hit_animal(d: Dragon, c: Creature, amount: float, strike: int) -> bool:
	var before := c.health
	var killed := session.fauna.damage(c.id, amount, -d.net_id, false, d.global_position)
	session.impact(d, c, before - maxf(c.health, 0.0), strike)
	return killed


## A player's dragon strikes with its claw (server).
func claw(peer: int) -> String:
	var player: NetPlayer = session.players.get(peer)
	if player == null:
		return "no such player"
	var d := player.dragon
	var ratios := session.settings.effective()
	var result := ""
	if d.vitals.dead:
		result = "dead"
	elif d.is_egg():
		result = "an egg"
	elif session.tick < player.claw_ready_tick:
		result = "too fast"
	elif not d.vitals.can_spend_stamina(d.def.claw_stamina, ratios):
		result = "too tired"
	else:
		player.claw_ready_tick = session.tick + CombatRules.cooldown_ticks(d.def.claw_cooldown, Engine.physics_ticks_per_second)
		d.vitals.spend_stamina(d.def.claw_stamina, ratios)
		player.claws += 1
		var slack := 0.0 if d.simulated else CombatRules.REMOTE_SLACK
		var hit := _claw_strike(d, ratios.damage_dealt, slack)
		player.dragon_hits += hit.z
		player.human_hits += hit.w
		var stone := session.castle_walls.claw(d, ratios.damage_dealt, slack)
		var wood := session.farm_buildings.claw(d, ratios.damage_dealt, slack)
		result = "hit %d, killed %d" % [hit.x, hit.y]
		if stone > 0:
			result += ", stone %d" % stone
		if wood > 0:
			result += ", wood %d" % wood
		if stone == 0 and wood == 0 and hit.x == 0:
			var knocked := knock_off(d)
			if knocked != "":
				result = knocked
	player.last_claw = result
	return result


## A claw strike that hit no animal or dragon knocks a thing (dry grass, a
## stick: `FloraDef.gives`) off the plant in front of `d` (server); it
## falls to the ground between the plant and the dragon. Returns what
## happened, or "" when no such plant is in reach.
func knock_off(d: Dragon) -> String:
	if givers == null or givers.is_empty() or d.motion.mode == DragonMode.SWIM:
		return ""
	var forward := Vector3(-sin(d.motion.yaw), 0.0, -cos(d.motion.yaw))
	var feet := d.global_position
	var plant := givers.nearest(feet + forward * d.def.claw_reach * 0.6, d.def.claw_reach * 0.7)
	if plant.is_empty():
		return ""
	var pdef: FloraDef = plant["def"]
	var now := server_now()
	if not session.gathered.give(plant["key"], pdef, now):
		return "the %s is bare" % pdef.display_name.to_lower()
	var base: Vector3 = plant["position"]
	var toward := Vector3(feet.x - base.x, 0.0, feet.z - base.z)
	var at := base + toward.normalized() * minf(1.2, toward.length() * 0.5) if toward.length() > 0.01 else base
	var item := session.make_thing(ThingDef.load_by_id(pdef.gives), ground_below(at + Vector3.UP * 3.0), d.motion.yaw + 1.3)
	things_knocked += 1
	return "knocked %s off the %s" % [item.label(), pdef.display_name.to_lower()]


## Server time (s) for regrowth of what was knocked off plants.
func server_now() -> float:
	return session.server_seconds()


## One claw strike of `d` (server): every animal, every dragon and every
## human player it may hurt in the arc in front of its chest.
## `animal_ratio`: what its damage to animals is multiplied by (a player's
## `damage_dealt`; dragons and humans get theirs in `hurt_dragon` /
## `hurt_body`). Returns (bodies hit, of them killed, dragons hit, human
## players hit).
func _claw_strike(d: Dragon, animal_ratio: float, slack: float) -> Vector4i:
	var chest := d.chest()
	var hits := 0
	var kills := 0
	var dragon_hits := 0
	for c: Creature in session.fauna.sim.creatures.values():
		if c.state == Creature.State.HELD or not CombatRules.claw_hits(d.def, chest, d.motion.yaw, CombatRules.centre(c), CombatRules.radius(c), slack):
			continue
		hits += 1
		if _hit_animal(d, c, d.def.claw_damage * animal_ratio, AttackPose.Kind.CLAW):
			kills += 1
	for other in dragon_targets(d):
		if not CombatRules.claw_hits(d.def, chest, d.motion.yaw, CombatRules.dragon_centre(other.def, other.global_position), CombatRules.dragon_radius(other.def), slack):
			continue
		hits += 1
		dragon_hits += 1
		session.impact(d, other, hurt_dragon(other, d.def.claw_damage, d), AttackPose.Kind.CLAW)
		if other.vitals.dead:
			kills += 1
	var human_hits := 0
	for h in human_targets(d):
		if not CombatRules.claw_hits(d.def, chest, d.motion.yaw, h.hit_centre(), h.hit_radius(), slack):
			continue
		hits += 1
		human_hits += 1
		session.impact(d, h, hurt_body(h, d.def.claw_damage, d.global_position, d), AttackPose.Kind.CLAW)
		if h.vitals.dead:
			kills += 1
	return Vector4i(hits, kills, dragon_hits, human_hits)


## A player's dragon sweeps its tail (server): everything behind and beside
## it in the tail's reach is hit. See docs/design/tail_sweep.md.
func tail(peer: int) -> String:
	var player: NetPlayer = session.players.get(peer)
	if player == null:
		return "no such player"
	var d := player.dragon
	var ratios := session.settings.effective()
	var result := ""
	if d.vitals.dead:
		result = "dead"
	elif d.is_egg():
		result = "an egg"
	elif session.tick < player.tail_ready_tick:
		result = "too fast"
	elif not d.vitals.can_spend_stamina(d.def.tail_stamina, ratios):
		result = "too tired"
	else:
		player.tail_ready_tick = session.tick + CombatRules.cooldown_ticks(d.def.tail_cooldown, Engine.physics_ticks_per_second)
		d.vitals.spend_stamina(d.def.tail_stamina, ratios)
		player.tails += 1
		var slack := 0.0 if d.simulated else CombatRules.REMOTE_SLACK
		var hit := _tail_strike(d, ratios.damage_dealt, slack)
		player.dragon_hits += hit.z
		player.human_hits += hit.w
		result = "hit %d, killed %d" % [hit.x, hit.y]
		if _level(d):
			player.levels += 1
			result += ", levelled"
	player.last_tail = result
	return result


## A sweep on the ground levels a disc round the dragon at its feet' height
## (server; docs/design/tail_sweep.md, "Levelling"). Not flying, swimming
## or climbing. Returns whether it levelled.
func _level(d: Dragon) -> bool:
	if d.motion.mode != DragonMode.GROUND or session.world == null:
		return false
	var op := TailRules.level_op(d.def, d.global_position)
	if not DigRules.above_floor(op):
		return false
	session.dig_at(op)
	return true


## One tail sweep of `d` (server): every animal, dragon and human it may
## hurt behind and beside its hips (CombatRules.tail_hits). Returns (bodies
## hit, of them killed, dragons hit, humans hit), as `_claw_strike`.
func _tail_strike(d: Dragon, animal_ratio: float, slack: float) -> Vector4i:
	var hips := TailRules.hips(d.def, d.global_position, d.motion.yaw)
	var yaw := d.motion.yaw
	var size := CombatRules.dragon_radius(d.def)
	var hits := 0
	var kills := 0
	var dragon_hits := 0
	for c: Creature in session.fauna.sim.creatures.values():
		if c.state == Creature.State.HELD or not CombatRules.tail_hits(d.def, hips, yaw, CombatRules.centre(c), CombatRules.radius(c), slack):
			continue
		hits += 1
		if _hit_animal(d, c, d.def.tail_damage * animal_ratio, AttackPose.Kind.TAIL):
			kills += 1
		else:
			c.effects.push(TailRules.away(hips, yaw, c.position, size, CombatRules.radius(c)),
					TailRules.knock(d.def.tail_knock, size, CombatRules.radius(c)), TailRules.KNOCK_SECONDS)
	for other in dragon_targets(d):
		if not CombatRules.tail_hits(d.def, hips, yaw, CombatRules.dragon_centre(other.def, other.global_position), CombatRules.dragon_radius(other.def), slack):
			continue
		hits += 1
		dragon_hits += 1
		session.impact(d, other, hurt_dragon(other, d.def.tail_damage, d), AttackPose.Kind.TAIL)
		if other.vitals.dead:
			kills += 1
		else:
			var r := CombatRules.dragon_radius(other.def)
			_knock_dragon(other, TailRules.away(hips, yaw, other.global_position, size, r) * TailRules.knock(d.def.tail_knock, size, r))
	var human_hits := 0
	for h in human_targets(d):
		if not CombatRules.tail_hits(d.def, hips, yaw, h.hit_centre(), h.hit_radius(), slack):
			continue
		hits += 1
		human_hits += 1
		session.impact(d, h, hurt_body(h, d.def.tail_damage, d.global_position, d), AttackPose.Kind.TAIL)
		if h.vitals.dead:
			kills += 1
		else:
			var hr := h.hit_radius()
			knock_body(h, TailRules.away(hips, yaw, h.global_position, size, hr) * TailRules.knock(d.def.tail_knock, size, hr), TailRules.KNOCK_SECONDS, 0.0)
	return Vector4i(hits, kills, dragon_hits, human_hits)


## A player's dragon beats its wings in one big downstroke (server): what
## is in the cone in front of it is blown back, and what is small enough is
## knocked down. No damage. See docs/design/wing_gust.md.
func gust(peer: int) -> String:
	var player: NetPlayer = session.players.get(peer)
	if player == null:
		return "no such player"
	var d := player.dragon
	var ratios := session.settings.effective()
	var result := ""
	if d.vitals.dead:
		result = "dead"
	elif d.is_egg():
		result = "an egg"
	elif d.motion.mode == DragonMode.CLING:
		result = "climbing"
	elif session.tick < player.gust_ready_tick:
		result = "too fast"
	elif not d.vitals.can_spend_stamina(d.def.gust_stamina, ratios):
		result = "too tired"
	else:
		player.gust_ready_tick = session.tick + CombatRules.cooldown_ticks(d.def.gust_cooldown, Engine.physics_ticks_per_second)
		d.vitals.spend_stamina(d.def.gust_stamina, ratios)
		player.gusts += 1
		var slack := 0.0 if d.simulated else CombatRules.REMOTE_SLACK
		var hit := _gust_strike(d, slack)
		player.dragon_hits += hit.z
		player.human_hits += hit.w
		result = "blew %d, knocked down %d" % [hit.x, hit.y]
	player.last_gust = result
	return result


## One wing gust of `d` (server): pushes every animal, dragon and human in
## its cone (GustRules) and knocks down the small ones. Returns (bodies
## blown, of them knocked down, dragons blown, humans blown).
func _gust_strike(d: Dragon, slack: float) -> Vector4i:
	var chest := d.chest()
	var yaw := d.motion.yaw
	var dir := GustRules.axis(yaw, d.motion.mode == DragonMode.AIR)
	var size := CombatRules.dragon_radius(d.def)
	session.world.fog.gust(chest, dir, d.def.gust_reach)
	var hits := 0
	var downs := 0
	var dragon_hits := 0
	for c: Creature in session.fauna.sim.creatures.values():
		if c.state == Creature.State.HELD or c.is_fish() or c.health <= 0.0:
			continue
		var at := CombatRules.centre(c)
		var r := CombatRules.radius(c)
		if not GustRules.hits(d.def, chest, dir, at, r, slack):
			continue
		hits += 1
		if _gust_creature(d, c, chest, GustRules.gap(chest, at, r), size, r):
			downs += 1
	for other in dragon_targets(d):
		var at := CombatRules.dragon_centre(other.def, other.global_position)
		var r := CombatRules.dragon_radius(other.def)
		if not GustRules.hits(d.def, chest, dir, at, r, slack):
			continue
		hits += 1
		dragon_hits += 1
		var speed := GustRules.knock(d.def, GustRules.gap(chest, at, r), size, r)
		_knock_dragon(other, GustRules.away(chest, yaw, other.global_position, false) * speed, GustRules.KNOCK_SECONDS)
	var human_hits := 0
	for h in human_targets(d):
		if not GustRules.hits(d.def, chest, dir, h.hit_centre(), h.hit_radius(), slack):
			continue
		hits += 1
		human_hits += 1
		var gap := GustRules.gap(chest, h.hit_centre(), h.hit_radius())
		var player: NetPlayer = session.players.get(h.owner_peer)
		if player != null and session.rides != null:
			session.rides.unhorse(player)
		var down := GustRules.knocks_down(size, h.hit_radius())
		var speed := GustRules.knock(d.def, gap, size, h.hit_radius())
		knock_body(h, GustRules.away(chest, yaw, h.global_position, down) * speed, GustRules.KNOCK_SECONDS,
				GustRules.down_seconds(d.def, gap) if down else 0.0)
		if down:
			downs += 1
	return Vector4i(hits, downs, dragon_hits, human_hits)


## Pushes a human player's body at `velocity` for `seconds` and knocks it
## down for `down` seconds (0: not) (server). Its owner moves it: the host's
## own directly, others by `gust_hit`. The server keeps the knocked-down
## time (its weapons are refused meanwhile) and lets its moves show the push.
func knock_body(h: HumanBody, velocity: Vector3, seconds: float, down: float) -> void:
	if h.vitals.dead:
		return
	var player: NetPlayer = session.players.get(h.owner_peer)
	if player != null:
		if down > 0.0:
			player.effects.knock_down(down)
		player.push_slack = velocity.length()
		player.push_slack_until = session.tick + CombatRules.cooldown_ticks(seconds + 0.5, Engine.physics_ticks_per_second)
	if h.simulated:
		h.motion.push(velocity, seconds)
		if down > 0.0:
			h.motion.knock_down(down)
	elif h.owner_peer != 0 and _connected():
		gust_hit.rpc_id(h.owner_peer, velocity, seconds, down)


## Blows one creature (server): pushed, and knocked down when it is small
## enough; a rider (or the rider of a horse in the gust) is thrown off and
## knocked down. Returns whether it (or its rider) was knocked down.
func _gust_creature(d: Dragon, c: Creature, chest: Vector3, gap: float, size: float, r: float) -> bool:
	var sim := session.fauna.sim
	var seconds := GustRules.down_seconds(d.def, gap)
	if MountRules.is_rider(c):
		sim.throw_rider(c, seconds, -d.net_id)
		c.effects.push(GustRules.away(chest, d.motion.yaw, c.position, true), GustRules.knock(d.def, gap, size, r), GustRules.KNOCK_SECONDS)
		return true
	var thrown := false
	if MountRules.is_ridden(c):
		thrown = sim.throw_rider(sim.creatures.get(c.mount_id), seconds, -d.net_id)
	var down := GustRules.knocks_down(size, r)
	var speed := GustRules.knock(d.def, gap, size, r)
	c.effects.push(GustRules.away(chest, d.motion.yaw, c.position, down), speed, GustRules.KNOCK_SECONDS)
	if down:
		c.effects.knock_down(seconds)
	return down or thrown


## Knocks a dragon at `velocity` for TailRules.KNOCK_SECONDS (server): an
## NPC dragon in its record; a player's dragon on the machine that moves
## it (this one for the host's own, else its owner's, `tail_hit`).
func _knock_dragon(target: Dragon, velocity: Vector3, seconds: float = TailRules.KNOCK_SECONDS) -> void:
	var npc := session.npc_of(target)
	if npc != null:
		npc.effects.push(velocity, velocity.length(), seconds)
		return
	if target.simulated:
		target.effects.push(velocity, velocity.length(), seconds)
	elif target.owner_peer != 0 and _connected():
		tail_hit.rpc_id(target.owner_peer, velocity, seconds)


## An NPC dragon strikes with its claw (server): the players' reach, arc
## and damage, its own cooldown, no stamina. Returns what happened.
func npc_claw(npc: NpcDragon) -> String:
	var d := npc.dragon
	if d.vitals.dead or d.is_egg():
		return "cannot"
	if session.tick < npc.claw_ready_tick:
		return "too fast"
	npc.claw_ready_tick = session.tick + CombatRules.cooldown_ticks(d.def.claw_cooldown, Engine.physics_ticks_per_second)
	d.claw_anim = Dragon.CLAW_ANIM
	npc.claws += 1
	var kills := npc.kills
	var hit := _claw_strike(d, 1.0, 0.0)
	# Animals and dragons (the dragons were counted by `hurt_dragon` too).
	npc.kills = kills + hit.y
	return "hit %d, killed %d" % [hit.x, hit.y]


## An NPC dragon bites (server): the animal or dragon nearest its teeth,
## by the players' reach and damage, with its own cooldown. It does not
## hold or carry what it bites. Returns what happened.
func npc_bite(npc: NpcDragon) -> String:
	var d := npc.dragon
	if d.vitals.dead or d.is_egg():
		return "cannot"
	if session.tick < npc.bite_ready_tick:
		return "too fast"
	npc.bite_ready_tick = session.tick + CombatRules.cooldown_ticks(d.def.bite_cooldown, Engine.physics_ticks_per_second)
	d.bite_anim = Dragon.BITE_ANIM
	npc.bites += 1
	var mouth := d.mouth()
	var target := _nearest_creature(d, mouth, 0.0)
	var foe := _nearest_dragon(d, mouth, 0.0)
	var man := _nearest_human(d, mouth, 0.0)
	var to_animal := INF if target == null else mouth.distance_to(CombatRules.centre(target)) - CombatRules.radius(target)
	var to_foe := INF if foe == null else _bite_gap(d, mouth, foe)
	if man != null and _human_gap(d, mouth, man) < minf(to_animal, to_foe):
		session.impact(d, man, hurt_body(man, d.def.bite_damage, d.global_position, d), AttackPose.Kind.BITE)
		return "%s %s" % ["killed" if man.vitals.dead else "bit", man.player_name]
	if foe != null and to_foe < to_animal:
		session.impact(d, foe, hurt_dragon(foe, d.def.bite_damage, d), AttackPose.Kind.BITE)
		return "%s %s" % ["killed" if foe.vitals.dead else "bit", foe.player_name]
	if target == null:
		return "nothing"
	if _hit_animal(d, target, d.def.bite_damage, AttackPose.Kind.BITE):
		npc.kills += 1
		return "killed %s" % target.def.id
	return "bit %s" % target.def.id


## Whether a claw strike of `d` now would hit the animal `c`, and whether
## a bite would reach it (server; for the brains of NPC dragons).
func claw_would_hit(d: Dragon, c: Creature) -> bool:
	return CombatRules.claw_hits(d.def, d.chest(), d.motion.yaw, CombatRules.centre(c), CombatRules.radius(c))


func bite_would_reach(d: Dragon, c: Creature) -> bool:
	return CombatRules.bite_reaches(d.def, d.mouth(), CombatRules.centre(c), CombatRules.radius(c))


## The same for another dragon (the ball it is hit as).
func claw_would_hit_dragon(d: Dragon, other: Dragon) -> bool:
	return CombatRules.claw_hits(d.def, d.chest(), d.motion.yaw, CombatRules.dragon_centre(other.def, other.global_position), CombatRules.dragon_radius(other.def))


func bite_would_reach_dragon(d: Dragon, other: Dragon) -> bool:
	return _bite_gap(d, d.mouth(), other) <= d.def.bite_reach


## Drops whatever the player carries from its mouth (server): it falls
## with the dragon's velocity (Falls). A human player carries nothing in a
## mouth: nothing to drop.
func drop(player: NetPlayer) -> void:
	var d := player.dragon
	if d == null:
		player.carried_item = 0
		player.held_creature = 0
		return
	var at := d.carry_point()
	if player.carried_item != 0:
		var item: FoodItem = session.world.items.items.get(player.carried_item)
		player.carried_item = 0
		if item != null:
			item.carried_by = 0
			falls.drop_item(item, at, d.motion.velocity, player.peer_id)
	if player.held_creature != 0:
		var c := session.fauna.sim.get_creature(player.held_creature)
		player.held_creature = 0
		if c != null:
			falls.drop_creature(c, at, d.motion.velocity, d.net_id)


## Where something let go at `p` comes to rest: the ground (or the sea
## floor) below it, or an ancient tree's branch or crown floor under it.
func ground_below(p: Vector3) -> Vector3:
	var s := _ground.sample_near(p.x, p.z, p.y)
	return Vector3(p.x, minf(s.x, p.y), p.z)


## Keeps carried things in the mouth, hurts held animals, and drops when the
## grip is released or the carrier dies (server).
func _update_grip(player: NetPlayer, dt: float) -> void:
	if player.carried_item == 0 and player.held_creature == 0:
		return
	var d := player.dragon
	var released := not d.input.bite and (d.simulated or session.tick >= player.grip_grace_tick)
	if released or d.vitals.dead or d.is_egg():
		drop(player)
		return
	var at := d.carry_point()
	if player.carried_item != 0:
		var item: FoodItem = session.world.items.items.get(player.carried_item)
		if item == null:
			player.carried_item = 0  # eaten up or rotted away
		else:
			item.position = at
	if player.held_creature != 0:
		var c := session.fauna.sim.get_creature(player.held_creature)
		if c == null:
			player.held_creature = 0
			return
		c.position = at
		c.yaw = d.motion.yaw
		if session.fauna.damage(c.id, d.def.grip_damage * session.settings.effective().damage_dealt * dt, -d.net_id):
			player.held_creature = 0
			var corpse := session.fauna.last_corpse
			if corpse != null:
				_grab_item(player, corpse)


func _grab_item(player: NetPlayer, item: FoodItem) -> bool:
	var d := player.dragon
	if not _nothing_carried(player) or item.carried_by != 0 or not CombatRules.can_carry(d.def, item.mass()):
		return false
	item.carried_by = d.net_id
	item.stop_falling()  # caught on the way down
	item.position = d.carry_point()
	item.version += 1
	player.carried_item = item.id
	player.grip_grace_tick = session.tick + roundi(GRIP_GRACE * Engine.physics_ticks_per_second)
	return true


func _nothing_carried(player: NetPlayer) -> bool:
	return player.carried_item == 0 and player.held_creature == 0


## The animals the teeth reach (server), none held.
func _creatures_in_reach(d: Dragon, mouth: Vector3, slack: float) -> Array[Creature]:
	var out: Array[Creature] = []
	for c: Creature in session.fauna.sim.creatures.values():
		if c.state != Creature.State.HELD and CombatRules.bite_reaches(d.def, mouth, CombatRules.centre(c), CombatRules.radius(c), slack):
			out.append(c)
	return out


## The items lying in pick-up reach of the mouth (server), none carried.
func _items_in_reach(mouth: Vector3, slack: float) -> Array[FoodItem]:
	var out: Array[FoodItem] = []
	for item: FoodItem in session.world.items.items.values():
		if item.carried_by == 0 and item.position.distance_to(mouth) - item.reach_extra() <= PICKUP_REACH + slack:
			out.append(item)
	return out


func _nearest_creature(d: Dragon, mouth: Vector3, slack: float) -> Creature:
	var best: Creature = null
	var best_d := INF
	for c: Creature in session.fauna.sim.creatures.values():
		if c.state == Creature.State.HELD:
			continue
		var at := CombatRules.centre(c)
		if not CombatRules.bite_reaches(d.def, mouth, at, CombatRules.radius(c), slack):
			continue
		var dist := mouth.distance_to(at)
		if dist < best_d:
			best_d = dist
			best = c
	return best


## The living dragon nearest the teeth that `d` may hurt and its bite
## reaches (server), or null.
func _nearest_dragon(d: Dragon, mouth: Vector3, slack: float) -> Dragon:
	var best: Dragon = null
	var best_gap := INF
	for other in dragon_targets(d):
		var gap := _bite_gap(d, mouth, other)
		if gap <= d.def.bite_reach + slack and gap < best_gap:
			best_gap = gap
			best = other
	return best


## Distance (m) from `d`'s teeth to another dragon's body (the head rises
## toward it).
static func _bite_gap(d: Dragon, mouth: Vector3, target: Dragon) -> float:
	var centre := CombatRules.dragon_centre(target.def, target.global_position)
	return CombatRules.bite_point(d.def, d.global_position, mouth, centre).distance_to(centre) - CombatRules.dragon_radius(target.def)


## The living human player nearest the teeth that `d` may hurt and its
## bite reaches (server), or null.
func _nearest_human(d: Dragon, mouth: Vector3, slack: float) -> HumanBody:
	var best: HumanBody = null
	var best_gap := INF
	for h in human_targets(d):
		var gap := _human_gap(d, mouth, h)
		if gap <= d.def.bite_reach + slack and gap < best_gap:
			best_gap = gap
			best = h
	return best


## Distance (m) from `d`'s teeth to a human player's body (the head rises
## toward it as toward a dragon).
static func _human_gap(d: Dragon, mouth: Vector3, h: HumanBody) -> float:
	var centre := h.hit_centre()
	return CombatRules.bite_point(d.def, d.global_position, mouth, centre).distance_to(centre) - h.hit_radius()


## Whether a bite or a claw strike of `d` now would reach the human player
## `h` (server; NPC brains, tests).
func bite_would_reach_human(d: Dragon, h: HumanBody) -> bool:
	return _human_gap(d, d.mouth(), h) <= d.def.bite_reach


func claw_would_hit_human(d: Dragon, h: HumanBody) -> bool:
	return CombatRules.claw_hits(d.def, d.chest(), d.motion.yaw, h.hit_centre(), h.hit_radius())


# --- Any machine --------------------------------------------------------------

## Whether the dragon has an animal, a dragon or food in bite reach, as far
## as this machine knows (for deciding to cling instead).
func _something_to_bite(d: Dragon) -> bool:
	var mouth := d.mouth()
	if session.world.items.nearest(mouth, PICKUP_REACH) != null:
		return true
	for other: Dragon in session.dragons.values():
		if other != d and not other.is_dead() and _bite_gap(d, mouth, other) <= d.def.bite_reach:
			return true
	var fauna := session.fauna
	if fauna.sim != null:
		return _nearest_creature(d, mouth, 0.0) != null
	for s: CreatureState in fauna.last_states.values():
		var def: FaunaDef = fauna.known.get(s.id)
		if def != null and s.held_by == 0 and mouth.distance_to(s.position) - def.length * 0.4 <= d.def.bite_reach + def.height * 0.5:
			return true
	return false


## Mass of what this dragon carries, as far as this machine knows.
func _carried_mass(d: Dragon) -> float:
	var item := session.world.items.carried_by(d.net_id) if session.world != null else null
	if item != null:
		return item.mass()
	var fauna := session.fauna
	if fauna.sim != null:
		for c: Creature in fauna.sim.creatures.values():
			if c.held_by == d.net_id:
				return c.def.mass_for(c.scale)
		return 0.0
	for s: CreatureState in fauna.last_states.values():
		if s.held_by == d.net_id and fauna.known.has(s.id):
			return (fauna.known[s.id] as FaunaDef).mass
	return 0.0


func _connected() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


@rpc("any_peer", "call_remote", "reliable")
func request_bite() -> void:
	if session.is_server():
		bite(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func request_claw() -> void:
	if session.is_server():
		claw(multiplayer.get_remote_sender_id())


## A player's dragon sleeps or wakes (server): the tail key while it rests
## on a wall or roof, or while it sleeps (DragonSleep;
## docs/design/gecko_climb.md). Returns what happened.
func toggle_sleep(peer: int) -> String:
	var player: NetPlayer = session.players.get(peer)
	if player == null or player.dragon == null:
		return "no such dragon"
	var d := player.dragon
	var still := d.motion.mode == DragonMode.CLING and (d.is_resting() or d.motion.velocity.length() < DragonClimb.HANG_SPEED)
	d.vitals.asleep = DragonSleep.press(d.vitals.asleep, still, d.is_egg(), d.vitals.dead)
	return "asleep" if d.vitals.asleep else "awake"


@rpc("any_peer", "call_remote", "reliable")
func request_sleep() -> void:
	if session.is_server():
		toggle_sleep(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func request_tail() -> void:
	if session.is_server():
		tail(multiplayer.get_remote_sender_id())


## The machine that moves this human body: a gust or a tail sweep pushed it
## (`velocity`, fading over `seconds`) and maybe knocked it down (`down` s).
@rpc("authority", "call_remote", "reliable")
func gust_hit(velocity: Vector3, seconds: float, down: float) -> void:
	var h := session.local_body as HumanBody
	if h == null or h.vitals.dead:
		return
	h.motion.push(velocity, seconds)
	if down > 0.0:
		h.motion.knock_down(down)


@rpc("any_peer", "call_remote", "reliable")
func request_gust() -> void:
	if session.is_server():
		gust(multiplayer.get_remote_sender_id())


## The machine that moves this dragon: another dragon's tail knocked it
## or a wing gust pushed it (`velocity`, fading over `seconds`).
@rpc("authority", "call_remote", "reliable")
func tail_hit(velocity: Vector3, seconds: float = TailRules.KNOCK_SECONDS) -> void:
	var d := session.local_dragon
	if d != null and not d.vitals.dead:
		d.effects.push(velocity, velocity.length(), seconds)

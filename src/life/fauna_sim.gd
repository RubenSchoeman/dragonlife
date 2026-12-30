class_name FaunaSim
extends RefCounted
## All living animals on the server and the loop that runs them: senses,
## brains (CreatureBrain, 4 per second, staggered), movement
## (CreatureMotion) and predators' bites. Animals near a player step 10
## times a second (the rate their states are sent and drawn at), far ones 5
## times. Plain class: deaths, bites on dragons
## and corpse eating come back as events for the Session side
## (FaunaService) to apply. See docs/design/fauna.md.

## Seconds per step for animals near a player, and for far ones.
const NEAR_STEP := 0.1
const FAR_STEP := 0.2
## Within this distance (m) of a player an animal counts as near.
const NEAR_RANGE := 150.0
## States in which it has its eye on a dragon already.
const ON_IT: Array[Creature.State] = [Creature.State.FLEE, Creature.State.CHASE, Creature.State.ATTACK, Creature.State.ALERT, Creature.State.SHOOT]
## Predators notice corpses within this distance (m).
const CORPSE_RANGE := 40.0
## Food a predator eats from a corpse per second (scaled by its size).
const PREDATOR_EAT_RATE := 2.0
## Spatial grid cell (m) for finding prey.
const GRID := 32.0
## Seconds a creature or human player that hurt a dragon stays a foe of
## the dragons' allies (the big cats).
const FOE_SECONDS := 30.0
## An archer's time between shots: the missile's cooldown × 1 ± this.
const SHOT_JITTER := 0.15

var terrain: CreatureTerrain
## Humans: finds a castle by its site id (StringName -> CastleSite or null).
var castles := func(_id: StringName) -> CastleSite: return null
## Farm animals: finds a farm by its id (StringName -> FarmSite or null).
var farms := func(_id: StringName) -> FarmSite: return null
## Farmers: a farm's FarmWork, FarmHerds and FarmPaths by its id, and the
## in-game hour (FaunaService sets them; tests set their own).
var farm_works := func(_id: StringName) -> FarmWork: return null
var farm_herds := func(_id: StringName) -> FarmHerds: return null
var farm_paths := func(_id: StringName) -> FarmPaths: return null
## A farm's road to its castle, the farm's end first (empty: none).
var farm_road := func(_id: StringName) -> PackedVector3Array: return PackedVector3Array()
var hours := func() -> float: return 12.0
## id -> Creature
var creatures := {}
var _next_id := 1
var _next_group := 1
var _events: Array[Dictionary] = []
## Humans: group -> how many of it have died (HumanBrain's morale).
var _group_dead := {}
## Humans: castle site id -> share of its garrison dead (GarrisonService).
var castle_losses := {}
## Seconds stepped so far, and farm id -> when it last raised its alarm.
var time := 0.0
var _farm_alarms := {}
## Who hurt a dragon lately: target id (a creature's id, or -net id of a
## human player, as Creature.target) -> sim time it stops being a foe.
var dragon_foes := {}


func _init(p_terrain: CreatureTerrain = null) -> void:
	terrain = p_terrain if p_terrain != null else CreatureTerrain.new()


## A new animal standing (or swimming) at `pos`.
func spawn(def: FaunaDef, scale: float, pos: Vector3, group: int = 0, yaw: float = 0.0) -> Creature:
	var c := Creature.new(_next_id, def, scale, pos)
	_next_id += 1
	c.group = group
	c.yaw = yaw
	if not c.is_fish():
		c.position.y = terrain.sample(pos.x, pos.z).x
	creatures[c.id] = c
	return c


func new_group() -> int:
	_next_group += 1
	return _next_group


func remove(id: int) -> void:
	var c: Creature = creatures.get(id)
	creatures.erase(id)
	if c != null and c.mount_id != 0:
		_unmount(c)


## Puts `rider` (a human) on `horse` (MountRules).
func mount(rider: Creature, horse: Creature) -> void:
	MountRules.mount(rider, horse)


## Throws a rider off its horse (a wing gust; server): the horse goes wild
## and bolts, the rider lands beside it, hurt by the fall
## (MountRules.thrown_damage) and knocked down for `down` seconds. Returns
## whether it was a rider and was thrown (it may die of the fall).
func throw_rider(rider: Creature, down: float, killer: int = 0) -> bool:
	if not MountRules.is_rider(rider):
		return false
	var horse: Creature = creatures.get(rider.mount_id)
	var speed := horse.speed if horse != null else 0.0
	_unmount(rider)
	if horse != null:
		var side := Vector3(-horse.forward().z, 0.0, horse.forward().x)
		var at := horse.position + side * (horse.def.length * 0.3 * horse.scale + 0.3)
		rider.position = Vector3(at.x, terrain.sample(at.x, at.z).x, at.z)
	rider.speed = 0.0
	rider.charge = 0
	rider.effects.knock_down(down)
	damage(rider.id, MountRules.thrown_damage(rider, speed), killer)
	return true


## Breaks the link of `c` with its partner (MountRules.unlink).
func _unmount(c: Creature) -> void:
	var other: Creature = creatures.get(c.mount_id)
	var ground := terrain.sample(other.position.x, other.position.z).x if other != null else 0.0
	var wild := new_group() if other != null and not MountRules.is_rider(other) else 0
	MountRules.unlink(c, other, ground, wild)


func get_creature(id: int) -> Creature:
	return creatures.get(id)


## Hurts an animal (a dragon's bite or claw, a predator; `breath`: fire,
## ice, water, rock, a burn); a human's armour takes its share first, and
## its shield when the hit comes `from` in front of it. A kill
## is reported as a "died" event and the animal removed. Returns true on a kill.
func damage(id: int, amount: float, killer: int = 0, breath: bool = false, from: Vector3 = Vector3.INF) -> bool:
	var c: Creature = creatures.get(id)
	if c == null:
		return false
	if c.def is HumanDef:
		var h := c.def as HumanDef
		amount = h.damage_taken(amount, breath)
		if from != Vector3.INF:
			amount *= h.shield_factor(c.forward(), from - c.position)
	elif c.def is SiegeDef:
		amount = (c.def as SiegeDef).damage_taken(amount, breath)
	if not c.hurt(amount):
		return false
	creatures.erase(id)
	if c.mount_id != 0:
		_unmount(c)
	if c.group != 0 and c.def.behaviour == FaunaDef.HUMAN:
		_group_dead[c.group] = int(_group_dead.get(c.group, 0)) + 1
	_events.append({"type": "died", "creature": c, "killer": killer})
	return true


## Something hurt a dragon (server): `foe` is a creature's id, or -net id
## of a human player. The dragons' allies go for it for FOE_SECONDS.
func dragon_attacked(foe: int) -> void:
	if foe != 0:
		dragon_foes[foe] = time + FOE_SECONDS


## One server step of `dt` seconds. `viewers`: player dragon positions.
## `dragons`: [{"id", "position", "length"[, "egg", "centre", "velocity",
## "raid", "raid_only"]}] of living dragons (an egg is prey to predators;
## other animals take no notice of it; archers aim at the centre and lead
## by the velocity; "raid": {nest id: RaidRules rank} for raiders of those
## nests; "raid_only": only raiders see it; "seen": in steam or fog, seen
## only within this many m). `corpses`:
## [{"id", "position"}] of corpses lying about. Returns the events since the
## last step: {"type": "died", "creature", "killer"}, {"type": "bite_dragon",
## "dragon", "damage", "creature"}, {"type": "eat", "item", "food"},
## {"type": "shoot", "creature", "ability", "origin", "velocity"}.
func step(dt: float, viewers: Array[Vector3], dragons: Array[Dictionary], corpses: Array[Dictionary]) -> Array[Dictionary]:
	time += dt
	if not dragon_foes.is_empty():
		for foe: int in dragon_foes.keys():
			if float(dragon_foes[foe]) < time or (foe > 0 and not creatures.has(foe)):
				dragon_foes.erase(foe)
	var grid := _build_grid()
	var groups := _group_centres()
	for c: Creature in creatures.values():
		if not creatures.has(c.id) or c.state == Creature.State.HELD:
			continue
		var interval := NEAR_STEP if _near_viewer(c.position, viewers) else FAR_STEP
		c.pending += dt
		if c.pending + 0.0001 < interval:
			continue
		var t := c.pending
		c.pending = 0.0
		c.attack_cooldown = maxf(c.attack_cooldown - t, 0.0)
		var partner: Creature = _partner(c)
		c.think_in -= t
		var down := c.effects.is_down()
		if c.think_in <= 0.0 and down:
			# Knocked down: no thinking until it is up again.
			c.think_in += CreatureBrain.THINK_INTERVAL
		elif c.think_in <= 0.0:
			var thought := CreatureBrain.THINK_INTERVAL - c.think_in
			c.think_in += CreatureBrain.THINK_INTERVAL
			if partner != null and not MountRules.is_rider(c):
				# A ridden horse goes where its rider wants (counted timers only).
				c.timer -= thought
				c.scared = maxf(c.scared - thought, 0.0)
			else:
				var s := _sense(c, dragons, corpses, grid, groups)
				CreatureBrain.think(c, s, thought)
				if partner != null:
					MountRules.command(c, partner, _strike_gap(c, s), s.castle != null and s.castle.covers(c.position.x, c.position.z))
				if c.shouted:
					_shout(c)
				if c.farm != &"" and c.state == Creature.State.FLEE and s.dragon_dist <= SallyRules.ALARM_REACH:
					_farm_alarm(c, s)
		if partner != null and MountRules.is_rider(c):
			# The horse carries it.
			MountRules.seat(c, partner)
		else:
			CreatureMotion.step(c, terrain, t)
			if partner != null:
				MountRules.seat(partner, c)
		var burnt := c.effects.step(t)
		if burnt > 0.0 and damage(c.id, burnt, c.effects.burn_source, true):
			continue
		if down:
			continue
		if c.charge == KnightCharge.CHARGE and partner != null:
			_lance(c, partner, dragons)
		if c.state == Creature.State.ATTACK and c.attack_cooldown <= 0.0:
			_attack(c, dragons)
		elif c.state == Creature.State.SHOOT and c.attack_cooldown <= 0.0:
			_shoot(c, dragons)
		elif c.state == Creature.State.EAT:
			var corpse := _nearest_corpse(c, corpses)
			if not corpse.is_empty():
				_events.append({"type": "eat", "item": corpse["id"], "food": PREDATOR_EAT_RATE * c.scale * t})
	return take_events()


## The events since they were last taken (and forgets them).
func take_events() -> Array[Dictionary]:
	var out := _events
	_events = []
	return out


## Number of animals by fauna id (the `fauna` command, tests).
func census() -> Dictionary:
	var out := {}
	for c: Creature in creatures.values():
		out[c.def.id] = int(out.get(c.def.id, 0)) + 1
	return out


func _near_viewer(pos: Vector3, viewers: Array[Vector3]) -> bool:
	for v in viewers:
		if Vector2(v.x - pos.x, v.z - pos.z).length_squared() < NEAR_RANGE * NEAR_RANGE:
			return true
	return false


## A human's alarm: every human of its castle (or its group, without one)
## within its `alarm_radius` hears of the dragon. Reported as a "shout" event.
func _shout(c: Creature) -> void:
	c.shouted = false
	var radius := (c.def as HumanDef).alarm_radius if c.def is HumanDef else 0.0
	for other: Creature in creatures.values():
		if other == c or other.def.behaviour != FaunaDef.HUMAN or other.state == Creature.State.FLEE:
			continue
		var same := other.castle == c.castle if c.castle != &"" else (c.group != 0 and other.group == c.group)
		if not same or other.position.distance_to(c.position) > radius:
			continue
		other.alarm_id = -c.target
		other.alarm_pos = c.alarm_pos
		other.alarm_time = HumanBrain.ALARM_SECONDS
	_events.append({"type": "shout", "creature": c})


## A farmer or pen animal runs from a dragon: its farm's alarm (a
## "farm_alarm" event {farm, dragon, position}), at most once every
## SallyRules.ALARM_EVERY s a farm.
func _farm_alarm(c: Creature, s: CreatureSenses) -> void:
	if time - float(_farm_alarms.get(c.farm, -INF)) < SallyRules.ALARM_EVERY:
		return
	_farm_alarms[c.farm] = time
	_events.append({"type": "farm_alarm", "farm": c.farm, "dragon": s.dragon_id, "position": s.dragon_pos, "creature": c})


## A charging knight's lance meets its dragon at a gallop (KnightCharge.hits):
## one strike (a "bite_dragon" and its cry), then it rides on through.
func _lance(c: Creature, horse: Creature, dragons: Array[Dictionary]) -> void:
	for d in dragons:
		if d["id"] != -c.target:
			continue
		if KnightCharge.hits(c, d["position"], float(d.get("length", 0.0))):
			c.charge = KnightCharge.PASS
			var dmg := KnightCharge.strike_damage(c.def as HumanDef, c.speed, horse.def.run_speed)
			_events.append({"type": "bite_dragon", "dragon": d["id"], "damage": dmg, "creature": c})
			_events.append({"type": "shout", "creature": c})
		return


func _attack(c: Creature, dragons: Array[Dictionary]) -> void:
	var on_horse := c.mount_id != 0
	var h := c.def as HumanDef
	c.attack_cooldown = h.strike_interval(on_horse) if h != null else c.def.attack_interval
	var bite := (h.strike_damage(on_horse) if h != null else c.def.bite_damage) * c.scale
	if c.target < 0:
		for d in dragons:
			var reach := HumanBrain.strike_range(c) * 2.0 + 2.0 + float(d.get("length", 0.0)) * 0.5
			if c.mount_id != 0:
				# Down from the saddle.
				reach += MountRules.REACH + MountRules.STRIKE_DOWN
			if d["id"] == -c.target and (d["position"] as Vector3).distance_to(c.position) <= reach:
				_events.append({"type": "bite_dragon", "dragon": d["id"], "damage": bite, "creature": c})
		return
	var prey: Creature = creatures.get(c.target)
	if prey != null and prey.position.distance_to(c.position) <= c.def.attack_range * maxf(c.scale, 0.5) + 1.0:
		damage(prey.id, bite, c.id)


## An archer lets go (or a catapult throws) at its target: a "shoot" event
## for the Session side to launch (AbilityService.fire_from). A catapult
## not yet turned to it waits a little longer.
func _shoot(c: Creature, dragons: Array[Dictionary]) -> void:
	var ab := missile_of(c.def)
	if ab == null:
		return
	for d in dragons:
		if d["id"] != -c.target:
			continue
		var target: Vector3 = d.get("centre", d["position"])
		if c.def is SiegeDef and not SiegeBrain.facing(c, target):
			c.attack_cooldown = SiegeBrain.RETRY
			return
		c.attack_cooldown = ab.cooldown * c.rng.randf_range(1.0 - SHOT_JITTER, 1.0 + SHOT_JITTER)
		var from := ArcherAim.release_point(c)
		if ArcherAim.in_range(ab, c.def, from, target):
			var vel := ArcherAim.aim(ab, c.def, from, target, d.get("velocity", Vector3.ZERO), c.rng)
			_events.append({"type": "shoot", "creature": c, "ability": ab, "origin": from, "velocity": vel})
		return
	c.attack_cooldown = ab.cooldown


## A mounted creature's partner (null = none). A link to one that is gone
## or held in a dragon's mouth is broken here.
func _partner(c: Creature) -> Creature:
	if c.mount_id == 0:
		return null
	var other: Creature = creatures.get(c.mount_id)
	if other == null or other.mount_id != c.id or other.state == Creature.State.HELD or not other.is_alive():
		if other != null and other.mount_id == c.id:
			_unmount(other)
		else:
			_unmount_lone(c)
		return null
	return other


## Its partner is gone: a rider is on foot, a horse goes wild.
func _unmount_lone(c: Creature) -> void:
	c.mount_id = 0
	if c.def.behaviour == FaunaDef.HUMAN:
		c.position.y = terrain.sample(c.position.x, c.position.z).x
	else:
		MountRules.go_wild(c, new_group())


## A rider chasing a dragon: how far (m, flat) it still has to go before it
## can strike (INF = not chasing).
static func _strike_gap(c: Creature, s: CreatureSenses) -> float:
	if c.state != Creature.State.CHASE or s.dragon_dist == INF or c.target != -s.dragon_id or c.charge != KnightCharge.NONE:
		return INF  # (a charging knight gallops through)
	var flat := Vector2(s.dragon_pos.x - c.position.x, s.dragon_pos.z - c.position.z).length()
	return maxf(flat - (c.def.attack_range * maxf(c.scale, 0.5) + MountRules.REACH + s.dragon_length * 0.5), 0.0)


## The ability a creature of `def` shoots (null = none).
static func missile_of(def: FaunaDef) -> AbilityDef:
	if def is HumanDef:
		return (def as HumanDef).missile_def()
	if def is SiegeDef:
		return (def as SiegeDef).missile_def()
	return null


func _sense(c: Creature, dragons: Array[Dictionary], corpses: Array[Dictionary], grid: Dictionary, groups: Dictionary) -> CreatureSenses:
	var s := CreatureSenses.new()
	var hunts := c.def.behaviour == FaunaDef.PREDATOR and not c.is_fish()
	# Raids on a nest (positive party ids) take on only their targets; a
	# sally (negative) fights what it sees round the farm.
	if c.raid > 0 and c.def.behaviour == FaunaDef.HUMAN:
		_sense_raid(c, s, dragons)
	for d in dragons:
		if s.raid_target:
			break
		if (not hunts and d.get("egg", false)) or d.get("raid_only", false):
			continue
		if d.get("human", false) and (c.def.behaviour == FaunaDef.HUMAN or RideRules.is_tame(c)):
			continue  # a human player is one of them; tame animals know it (docs/design/human_player.md)
		var p: Vector3 = d["position"]
		var dist := p.distance_to(c.position)
		if dist > float(d.get("seen", INF)) * (FogRules.SEEN_KNOWN if c.state in ON_IT else 1.0):
			continue  # in a steam cloud or in fog
		if c.raid > 0 and dist >= HumanBrain.CLOSE:
			continue  # a raider takes on only its targets, or a dragon right by it
		if dist < s.dragon_dist:
			_sense_dragon(s, d, dist)
	if c.group != 0 and groups.has(c.group):
		var g: Array = groups[c.group]
		if int(g[1]) > 1:
			# Centre of the others: remove itself from the sum.
			s.group_centre = ((g[0] as Vector3) - c.position) / float(int(g[1]) - 1)
		if c.def.herd or c.farm != &"":
			s.herd_alarm = g[2]  # a pen is one herd
	if c.def.behaviour == FaunaDef.SIEGE:
		var reach := (c.def as SiegeDef).crew_reach
		for other: Creature in creatures.values():
			if other.post_of == c.id and other.state != Creature.State.FLEE \
					and Vector2(other.position.x - c.position.x, other.position.z - c.position.z).length() <= reach:
				s.crew_near += 1
		return s
	if c.castle != &"":
		s.castle = castles.call(c.castle)
	if c.farm != &"":
		s.farm = farms.call(c.farm)
		if c.def.behaviour == FaunaDef.HUMAN:
			s.farm_work = farm_works.call(c.farm)
			s.farm_herds = farm_herds.call(c.farm)
			s.farm_paths = farm_paths.call(c.farm)
			s.farm_road = farm_road.call(c.farm)
			s.hours = hours.call()
	if c.def.behaviour == FaunaDef.HUMAN:
		if c.post_of != 0:
			var post: Creature = creatures.get(c.post_of)
			if post != null:
				s.post_pos = post.position
				s.post_yaw = post.yaw
		if s.dragon_dist < INF:
			# Over the ground under it, or over the human when it stands
			# higher (up an ancient tree with the dragon).
			s.dragon_above = s.dragon_pos.y - maxf(terrain.sample(s.dragon_pos.x, s.dragon_pos.z).x, c.position.y)
		_sense_tree(c, s)
		var dead := int(_group_dead.get(c.group, 0)) if c.group != 0 else 0
		if dead > 0:
			var alive := int((groups.get(c.group, [Vector3.ZERO, 1]) as Array)[1])
			s.group_lost = float(dead) / float(dead + alive)
		s.group_lost = maxf(s.group_lost, float(castle_losses.get(c.castle, 0.0)))
		return s
	if c.def.behaviour != FaunaDef.PREDATOR and not c.is_fish():
		_find_hunter(c, s, grid)
	if c.def.behaviour == FaunaDef.PREDATOR:
		if c.def.dragon_ally and not dragon_foes.is_empty():
			_find_foe(c, s, dragons)
		if c.def.climbs_trees:
			_sense_climb(c, s)
		var corpse := _nearest_corpse(c, corpses)
		if not corpse.is_empty():
			s.corpse_pos = corpse["position"]
		if not c.def.prey.is_empty():
			_find_prey(c, s, grid)
	return s


## A raider whose goal (its target, else its nest) stands up in an ancient
## tree's crown, and which is not up there itself: where to start climbing.
func _sense_tree(c: Creature, s: CreatureSenses) -> void:
	if c.raid == 0 or c.raid_home or c.climbing:
		return
	var goal := s.dragon_pos if s.raid_target else c.raid_to
	if goal == Vector3.INF:
		return
	var tree := terrain.tree_at(goal.x, goal.z)
	if tree == null or not tree.in_crown(goal + Vector3.UP * 0.5):
		return
	var ground := terrain.sample(goal.x, goal.z).x
	if goal.y - ground < ClimbRules.UP_A_TREE or c.position.y > goal.y - HumanBrain.STRIKE_HEIGHT:
		return
	s.climb_from = ClimbRules.npc_foot(tree, c.position, terrain.sample(c.position.x, c.position.z).x)


## A cat that climbs (CatClimb): whether its foe is up the tree it rests
## in; else the ancient tree its foe is up; else, up an ancient tree itself,
## the way down; else, choosing what to do next, a tree near to rest in.
func _sense_climb(c: Creature, s: CreatureSenses) -> void:
	var up := Vector3.UP * 0.5
	if CatClimb.in_tree(c):
		var site: AncientTreeSite = c.tree["site"]
		s.foe_up_here = site != null and s.foe_pos != Vector3.INF and site.in_crown(s.foe_pos + up)
		return
	var ground := terrain.sample(c.position.x, c.position.z).x
	if s.foe_pos != Vector3.INF:
		var tree := terrain.tree_at(s.foe_pos.x, s.foe_pos.z)
		if tree != null and tree.in_crown(s.foe_pos + up) and s.foe_pos.y - terrain.sample(s.foe_pos.x, s.foe_pos.z).x > ClimbRules.UP_A_TREE \
				and c.position.y < s.foe_pos.y - HumanBrain.STRIKE_HEIGHT:
			s.foe_tree = terrain.grounded(CatClimb.ancient_tree(tree, c.position, ground))
		return
	if c.position.y - ground > ClimbRules.UP_A_TREE:
		var here := terrain.tree_at(c.position.x, c.position.z)
		if here != null:
			s.down_tree = terrain.grounded(CatClimb.ancient_tree(here, c.position, ground))
		return
	# Its spell ends this think (the brain counts the timer down first).
	if c.timer <= CreatureBrain.THINK_INTERVAL * 1.5 and c.tree_goal.is_empty():
		s.rest_tree = terrain.rest_tree(c.position)


func _sense_dragon(s: CreatureSenses, d: Dictionary, dist: float) -> void:
	s.dragon_dist = dist
	s.dragon_pos = d["position"]
	s.dragon_length = d["length"]
	s.dragon_id = d["id"]
	s.dragon_centre = d.get("centre", Vector3.INF)
	s.dragon_velocity = d.get("velocity", Vector3.ZERO)


## A raider on its way to (or at) the nest: the target it goes for among
## `dragons` whose "raid" ({nest id: RaidRules rank}) names its nest, within
## RaidRules.AREA of the nest: the lowest rank, then the nearest.
func _sense_raid(c: Creature, s: CreatureSenses, dragons: Array[Dictionary]) -> void:
	if c.raid_home:
		return
	var best_rank := 1 << 30
	for d in dragons:
		var ranks: Dictionary = d.get("raid", {})
		if not ranks.has(c.raid_nest):
			continue
		var p: Vector3 = d["position"]
		if Vector2(p.x - c.raid_to.x, p.z - c.raid_to.z).length() > RaidRules.AREA:
			continue
		var rank := int(ranks[c.raid_nest])
		var dist := p.distance_to(c.position)
		if rank < best_rank or (rank == best_rank and dist < s.dragon_dist):
			best_rank = rank
			_sense_dragon(s, d, dist)
			s.raid_target = true


## A friend of dragons: the nearest of `dragon_foes` within its defend range
## (a creature, or a human player among `dragons`).
func _find_foe(c: Creature, s: CreatureSenses, dragons: Array[Dictionary]) -> void:
	var best := INF
	for foe: int in dragon_foes:
		var at := Vector3.INF
		if foe > 0:
			var other: Creature = creatures.get(foe)
			if other != null and other != c and other.state != Creature.State.HELD:
				at = other.position
		else:
			for d in dragons:
				if d["id"] == -foe:
					at = d["position"]
					break
		if at == Vector3.INF:
			continue
		var dist := at.distance_to(c.position)
		# A cat that climbs measures flat: a foe up a tree over it is near.
		var reach := Vector2(at.x - c.position.x, at.z - c.position.z).length() if c.def.climbs_trees else dist
		if reach < best and reach < c.def.defend_range:
			best = reach
			s.foe_dist = dist
			s.foe_pos = at
			s.foe_target = foe


func _nearest_corpse(c: Creature, corpses: Array[Dictionary]) -> Dictionary:
	var best := {}
	var best_d := CORPSE_RANGE
	for corpse in corpses:
		var dist := (corpse["position"] as Vector3).distance_to(c.position)
		if dist < best_d:
			best_d = dist
			best = corpse
	return best


func _find_prey(c: Creature, s: CreatureSenses, grid: Dictionary) -> void:
	var reach := int(ceil(CreatureBrain.HUNT_RANGE / GRID))
	var home := _cell(c.position)
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			for other: Creature in grid.get(home + Vector2i(dx, dz), []):
				if other == c or other.state == Creature.State.HELD or not c.def.prey.has(other.def.id):
					continue
				var dist := other.position.distance_to(c.position)
				if dist < s.prey_dist:
					s.prey_dist = dist
					s.prey = other


## The nearest predator that hunts `c`, within its flee distance.
func _find_hunter(c: Creature, s: CreatureSenses, grid: Dictionary) -> void:
	var reach := int(ceil(c.def.flee_distance / GRID))
	var home := _cell(c.position)
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			for other: Creature in grid.get(home + Vector2i(dx, dz), []):
				if other.def.behaviour != FaunaDef.PREDATOR or not other.def.prey.has(c.def.id) or other.state == Creature.State.HELD:
					continue
				var dist := other.position.distance_to(c.position)
				if dist < s.predator_dist and dist < c.def.flee_distance:
					s.predator_dist = dist
					s.predator_pos = other.position


func _build_grid() -> Dictionary:
	var grid := {}
	for c: Creature in creatures.values():
		var key := _cell(c.position)
		if not grid.has(key):
			grid[key] = []
		grid[key].append(c)
	return grid


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / GRID), floori(p.z / GRID))


## group -> [sum of positions, count, a danger one member sees (INF = none)]
func _group_centres() -> Dictionary:
	var out := {}
	for c: Creature in creatures.values():
		if c.group == 0:
			continue
		var g: Array = out.get(c.group, [Vector3.ZERO, 0, Vector3.INF])
		g[0] = (g[0] as Vector3) + c.position
		g[1] = int(g[1]) + 1
		if c.spooked_by != Vector3.INF:
			g[2] = c.spooked_by
		out[c.group] = g
	return out

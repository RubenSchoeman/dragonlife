class_name CreatureBrain
extends RefCounted
## Decides what an animal does: graze, wander, flee, chase, attack, swim.
## Plain rules: reads the creature and what it senses, writes its state and
## wishes (want_dir, want_speed, want_y, target). FaunaSim carries out
## attacks. See docs/design/fauna.md, "Fauna".

## Seconds between decisions (a fleeing animal still turns every step).
const THINK_INTERVAL := 0.25
## Predators hunt prey within this distance (m) and small dragons within
## SMALL_DRAGON_RANGE.
const HUNT_RANGE := 60.0
const SMALL_DRAGON_RANGE := 30.0
## Chasing, a predator runs no faster (m/s) than this times its distance
## to the target (m), down to its walking speed.
const CLOSE_IN := 2.0
## Seconds a predator eats after a kill, then is full.
const EAT_SECONDS := 15.0
const FULL_SECONDS := 90.0
## Zigzag: prey changes its flight heading this often (s) by up to this angle.
const ZIGZAG_EVERY := 0.5
const ZIGZAG_ANGLE := 0.7
## Fish flee a dragon no more than this far above the water.
const FISH_THREAT_HEIGHT := 4.0


## One decision. `dt`: seconds since the last one.
static func think(c: Creature, s: CreatureSenses, dt: float) -> void:
	c.timer -= dt
	c.tired = maxf(c.tired - dt, 0.0)
	c.full = maxf(c.full - dt, 0.0)
	c.scared = maxf(c.scared - dt, 0.0)
	if c.state == Creature.State.HELD:
		return
	if c.def.behaviour == FaunaDef.HUMAN:
		if c.farm != &"" and s.farm_work != null:
			FarmerBrain.think(c, s, dt)
		else:
			HumanBrain.think(c, s, dt)
		return
	if c.def.behaviour == FaunaDef.SIEGE:
		SiegeBrain.think(c, s, dt)
		return
	if c.castle != &"" and s.castle != null:
		TameBrain.think(c, s, dt)
		return
	if c.farm != &"" and s.farm != null:
		PenBrain.think(c, s, dt)
		return
	if c.scared > 0.0 and c.effects.hit_from != Vector3.INF:
		_run_from_hit(c)
		return
	if c.is_fish():
		_fish(c, s)
		return
	match c.def.behaviour:
		FaunaDef.PREDATOR:
			_predator(c, s, dt)
		_:
			if not _flee(c, s, dt):
				_idle(c, s)


## Hit by an ability (burnt, frozen, soaked): runs (fish: dives) away from
## where the hit came from, predators too.
static func _run_from_hit(c: Creature) -> void:
	var away := Vector3(c.position.x - c.effects.hit_from.x, 0.0, c.position.z - c.effects.hit_from.z).normalized()
	if away == Vector3.ZERO:
		away = c.forward()
	if c.blocked:
		away = away.rotated(Vector3.UP, PI * 0.5 * (1.0 if c.id % 2 == 0 else -1.0))
	c.state = Creature.State.FLEE
	c.target = 0
	c.want_dir = away
	c.want_speed = c.def.run_speed
	if c.is_fish():
		c.want_y = -INF


## True when it is (still) running from a dragon.
static func _flee(c: Creature, s: CreatureSenses, dt: float) -> bool:
	var fleeing := c.state == Creature.State.FLEE
	var threat := s.threat() if c.def.behaviour != FaunaDef.PREDATOR else [s.dragon_pos, s.dragon_dist]
	var threat_pos: Vector3 = threat[0]
	var scared := float(threat[1]) < (c.def.calm_distance if fleeing else c.def.flee_distance)
	c.spooked_by = threat_pos if scared else Vector3.INF
	if not scared and c.def.herd and s.herd_alarm != Vector3.INF:
		# A herd runs together from what one of them saw.
		threat_pos = s.herd_alarm
		scared = true
	if not scared:
		if fleeing:
			c.flee_time = 0.0
			_start_idle(c)
		return false
	if not fleeing:
		c.state = Creature.State.FLEE
		c.timer = 0.0
	c.flee_time += dt
	if c.flee_time > c.def.flee_seconds and c.tired <= 0.0:
		c.tired = c.def.rest_seconds
		c.flee_time = 0.0
	var away := Vector3(c.position.x - threat_pos.x, 0.0, c.position.z - threat_pos.z).normalized()
	if away == Vector3.ZERO:
		away = c.forward()
	if c.def.behaviour == FaunaDef.PREY:
		if c.timer <= 0.0:
			c.timer = ZIGZAG_EVERY
			c.zigzag = c.rng.randf_range(-ZIGZAG_ANGLE, ZIGZAG_ANGLE)
		away = away.rotated(Vector3.UP, c.zigzag)
	if c.blocked:
		# Cornered by water or a cliff: run along it instead.
		away = away.rotated(Vector3.UP, PI * 0.5 * (1.0 if c.id % 2 == 0 else -1.0))
	c.want_dir = away
	c.want_speed = c.def.walk_speed * 1.5 if c.tired > 0.0 else c.def.run_speed
	return true


## Grazing, wandering and keeping near the group and home.
static func _idle(c: Creature, s: CreatureSenses) -> void:
	if c.state == Creature.State.FLEE or c.state == Creature.State.CHASE or c.state == Creature.State.ATTACK:
		_start_idle(c)
	if c.blocked and c.state == Creature.State.WANDER:
		c.want_dir = c.want_dir.rotated(Vector3.UP, c.rng.randf_range(PI * 0.5, PI * 1.5))
		c.blocked = false
	if c.timer > 0.0:
		return
	if c.def.climbs_trees and not s.rest_tree.is_empty() and c.rng.randf() < CatClimb.REST_CHANCE:
		CatClimb.go_rest(c, s.rest_tree)
		return
	if c.rng.randf() < 0.45:
		c.state = Creature.State.GRAZE
		c.want_speed = 0.0
		c.timer = c.rng.randf_range(3.0, 9.0)
		return
	c.state = Creature.State.WANDER
	c.timer = c.rng.randf_range(3.0, 8.0)
	c.want_speed = c.def.walk_speed
	var to_home := Vector3(c.home.x - c.position.x, 0.0, c.home.z - c.position.z)
	if s.group_centre != Vector3.INF and c.position.distance_to(s.group_centre) > c.def.group_radius:
		c.want_dir = Vector3(s.group_centre.x - c.position.x, 0.0, s.group_centre.z - c.position.z).normalized()
	elif to_home.length() > c.def.home_radius:
		c.want_dir = to_home.normalized()
	else:
		var a := c.rng.randf() * TAU
		c.want_dir = Vector3(-sin(a), 0.0, -cos(a))


static func _start_idle(c: Creature) -> void:
	c.state = Creature.State.IDLE
	c.want_speed = 0.0
	c.want_y = NAN
	c.target = 0
	c.timer = 0.0


static func _predator(c: Creature, s: CreatureSenses, dt: float) -> void:
	if c.def.climbs_trees and CatClimb.think(c, s, c.full <= 0.0 and s.prey != null and s.prey_dist < HUNT_RANGE):
		return
	var ally := c.def.dragon_ally
	if ally and s.foe_target != 0 and s.foe_dist < c.def.defend_range:
		# A friend of dragons goes for what hurt one, whatever it was doing.
		_chase_or_attack(c, s.foe_pos, s.foe_dist, s.foe_target)
		return
	var small_dragon := not ally and s.dragon_length > 0.0 and s.dragon_length < c.def.attack_dragon_below
	# A dragon too big to hunt is a threat (never to a friend of dragons).
	if not ally and not small_dragon and _flee(c, s, dt):
		c.target = 0
		return
	if c.state == Creature.State.EAT:
		if c.timer > 0.0 and s.corpse_pos != Vector3.INF:
			c.want_speed = 0.0
			return
		c.full = FULL_SECONDS
		_start_idle(c)
	if c.full <= 0.0:
		if s.corpse_pos != Vector3.INF:
			var to_corpse := Vector3(s.corpse_pos.x - c.position.x, 0.0, s.corpse_pos.z - c.position.z)
			if to_corpse.length() < c.def.attack_range + 0.5:
				c.state = Creature.State.EAT
				c.timer = EAT_SECONDS
				c.want_speed = 0.0
				return
			_chase(c, to_corpse, 0)
			return
		if small_dragon and s.dragon_dist < SMALL_DRAGON_RANGE:
			_chase_or_attack(c, s.dragon_pos, s.dragon_dist, -s.dragon_id)
			return
		if s.prey != null and s.prey_dist < HUNT_RANGE:
			_chase_or_attack(c, s.prey.position, s.prey_dist, s.prey.id)
			return
	_idle(c, s)


static func _chase_or_attack(c: Creature, where: Vector3, dist: float, target: int) -> void:
	if dist <= c.def.attack_range * maxf(c.scale, 0.5):
		c.state = Creature.State.ATTACK
		c.target = target
		c.want_speed = 0.0
		var to := Vector3(where.x - c.position.x, 0.0, where.z - c.position.z)
		if to != Vector3.ZERO:
			c.want_dir = to.normalized()
		return
	_chase(c, Vector3(where.x - c.position.x, 0.0, where.z - c.position.z), target)
	# Close in, it slows so as not to run past something that stands still
	# (an egg) between two decisions.
	c.want_speed = minf(c.want_speed, maxf(dist * CLOSE_IN, c.def.walk_speed))


static func _chase(c: Creature, to: Vector3, target: int) -> void:
	c.state = Creature.State.CHASE
	c.target = target
	if to != Vector3.ZERO:
		c.want_dir = to.normalized()
	c.want_speed = c.def.walk_speed * 1.5 if c.tired > 0.0 else c.def.run_speed


static func _fish(c: Creature, s: CreatureSenses) -> void:
	var threat := s.dragon_dist < c.def.flee_distance and s.dragon_pos.y < TerrainShape.SEA_LEVEL + FISH_THREAT_HEIGHT
	if threat:
		c.state = Creature.State.FLEE
		c.want_dir = Vector3(c.position.x - s.dragon_pos.x, 0.0, c.position.z - s.dragon_pos.z).normalized()
		c.want_speed = c.def.run_speed
		c.want_y = -INF  # dive
		return
	if c.state == Creature.State.FLEE:
		c.timer = 0.0
	if c.blocked:
		c.want_dir = c.want_dir.rotated(Vector3.UP, c.rng.randf_range(PI * 0.6, PI * 1.4))
		c.blocked = false
	if c.timer > 0.0:
		return
	c.state = Creature.State.SWIM
	c.timer = c.rng.randf_range(2.0, 6.0)
	c.want_speed = c.def.walk_speed * c.rng.randf_range(0.5, 1.2)
	var to_home := Vector3(c.home.x - c.position.x, 0.0, c.home.z - c.position.z)
	if to_home.length() > c.def.home_radius:
		c.want_dir = to_home.normalized()
	else:
		var a := c.rng.randf() * TAU
		c.want_dir = Vector3(-sin(a), 0.0, -cos(a))
	c.want_y = c.rng.randf()  # share of the way from the floor to the top of its depth range

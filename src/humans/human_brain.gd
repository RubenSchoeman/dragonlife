class_name HumanBrain
extends RefCounted
## Decides what a human soldier does: patrol the courtyard, spot a dragon
## (by its size), stop and shout the alarm, chase it (out through the gate
## if need be) and strike it, and run when its heart breaks. Plain rules,
## called by CreatureBrain.think for behaviour `human`; FaunaSim spreads the
## shout and carries out the swings. See docs/design/humans.md, "Brain".

## A dragon this long (m) is seen at the full `sight`; smaller ones nearer.
const ADULT_LENGTH := 2.4
## Sight × clamp(length / ADULT_LENGTH, these).
const SIGHT_MIN := 0.33
const SIGHT_MAX := 1.5
## Only dragons within this distance (m) of its home are its business...
const LEASH := 120.0
## A mounted human chases a dragon this far (m) from home (out across the
## plain round its castle).
const MOUNTED_LEASH := 400.0
## A mounted human going back to a patrol spot this far (m) off canters
## (half its run: MountRules.horse_speed makes it half a gallop).
const RIDE_HOME := 30.0
## ...unless one is this close (m).
const CLOSE := 8.0
## A dragon this high (m) over the ground is watched, not chased.
const HIGH_FLYER := 60.0
## It can strike a dragon whose middle is at most this far above or below.
const STRIKE_HEIGHT := 3.0
## Seconds it stands, faces the dragon and shouts on first sight.
const ALERT_SECONDS := 1.0
## Seconds a heard alarm lasts (it heads for where the dragon was).
const ALARM_SECONDS := 20.0
## Patrol: pause this long (s) at a spot, and count a spot reached within
## this distance (m).
const PAUSE_MIN := 2.0
const PAUSE_MAX := 7.0
const ARRIVED := 1.2
## Patrolling without a castle: wander this far (m) from home; on a wall,
## this far along it.
const WANDER := 12.0
const WALL_WANDER := 3.0
## Fleeing: once the dragon is past `calm_distance`, it runs on this long (s).
const CALM_SECONDS := 4.0
## A blocked raider tries the other way round after this many seconds.
const DETOUR_SECONDS := 3.0
## Archers: the first arrow leaves this share of the missile's cooldown
## after it starts drawing (BipedPose.BOW_RELEASE: the pose lets go then).
const DRAW_SHARE := BipedPose.BOW_RELEASE


## One decision (timers other than the alarm's are counted by CreatureBrain).
static func think(c: Creature, s: CreatureSenses, dt: float) -> void:
	var h := c.def as HumanDef
	c.alarm_time = maxf(c.alarm_time - dt, 0.0)
	if c.alarm_time <= 0.0:
		c.alarm_id = 0
	var seen := sees(c, s)
	if (seen or c.state == Creature.State.FLEE) and broken(c, s):
		_flee(c, s, h)
		return
	if c.state == Creature.State.FLEE:
		_start_patrol(c)
	if c.raid != 0:
		_raid(c, s, seen, dt)
		return
	if _crew(c, s, seen):
		return
	if seen:
		_fight(c, s, dt)
		return
	if c.alarm_id != 0 and c.alarm_pos != Vector3.INF:
		_answer_alarm(c, s)
		return
	if RoadFollow.is_on_trip(c):
		RoadFollow.think(c, s.castle)
		return
	if c.state in [Creature.State.CHASE, Creature.State.ATTACK, Creature.State.ALERT, Creature.State.SHOOT]:
		_start_patrol(c)
	_patrol(c, s)


## Whether it notices the nearest dragon: within its sight, scaled by the
## dragon's size, and near its home (or right by it).
static func sees(c: Creature, s: CreatureSenses) -> bool:
	if s.dragon_dist == INF:
		return false
	if s.raid_target or s.dragon_dist < CLOSE:
		return true
	# On a road its business is round where it is, not round its home.
	var centre := c.position if RoadFollow.is_on_trip(c) else c.home
	if Vector2(s.dragon_pos.x - centre.x, s.dragon_pos.z - centre.z).length() > leash(c):
		return false
	return s.dragon_dist <= sight_range(c.def as HumanDef, s.dragon_length)


## How far (m) from its home a dragon is its business: farther on a horse.
static func leash(c: Creature) -> float:
	return MOUNTED_LEASH if c.mount_id != 0 else LEASH


## How far (m) a human of `h` sees a dragon `length` long.
static func sight_range(h: HumanDef, length: float) -> float:
	return h.sight * clampf(length / ADULT_LENGTH, SIGHT_MIN, SIGHT_MAX)


## Whether its heart is broken: hurt past its morale, or too many of its
## group dead.
static func broken(c: Creature, s: CreatureSenses) -> bool:
	var morale := (c.def as HumanDef).morale
	return c.health_fraction() < 1.0 - morale or s.group_lost > morale


## Within reach to strike a dragon of `length` at `dist` (m flat) and
## `rise` (m, its middle over the human's feet). A rider reaches farther,
## and down from the saddle (MountRules).
static func in_reach(c: Creature, flat: float, rise: float, length: float) -> bool:
	var reach := strike_range(c) * maxf(c.scale, 0.5) + length * 0.5
	var below := STRIKE_HEIGHT
	if c.mount_id != 0:
		reach += MountRules.REACH
		below += MountRules.STRIKE_DOWN
	return flat <= reach and rise <= STRIKE_HEIGHT and rise >= -below


## Reach (m) of the weapon in its hand (a knight on foot: its sword).
static func strike_range(c: Creature) -> float:
	return (c.def as HumanDef).strike_range(c.mount_id != 0) if c.def is HumanDef else c.def.attack_range


static func _fight(c: Creature, s: CreatureSenses, dt: float = CreatureBrain.THINK_INTERVAL) -> void:
	var to := Vector3(s.dragon_pos.x - c.position.x, 0.0, s.dragon_pos.z - c.position.z)
	var first := c.target != -s.dragon_id or not (c.state in [Creature.State.ALERT, Creature.State.CHASE, Creature.State.ATTACK, Creature.State.SHOOT])
	c.target = -s.dragon_id
	c.alarm_pos = s.dragon_pos
	if first:
		# Stop, face it and shout.
		c.state = Creature.State.ALERT
		c.timer = ALERT_SECONDS
		c.want_speed = 0.0
		c.shouted = true
		if to != Vector3.ZERO:
			c.want_dir = to.normalized()
		return
	if c.state == Creature.State.ALERT and c.timer > 0.0:
		if to != Vector3.ZERO:
			c.want_dir = to.normalized()
		return
	var ab := (c.def as HumanDef).missile_def()
	if ab != null:
		_archer(c, s, ab, to)
		return
	if s.dragon_above > HIGH_FLYER:
		# Out of reach: gather in the courtyard (or at home) and watch it.
		c.state = Creature.State.ALERT
		var gather := c.raid_to if c.raid != 0 and not c.raid_home else (s.castle.centre if s.castle != null else c.home)
		var go := Vector3(gather.x - c.position.x, 0.0, gather.z - c.position.z)
		if go.length() > 3.0:
			c.want_dir = route(c, s.castle, gather)
			c.want_speed = c.def.run_speed
		else:
			c.want_speed = 0.0
			if to != Vector3.ZERO:
				c.want_dir = to.normalized()
		return
	if KnightCharge.applies(c, s):
		KnightCharge.think(c, s, dt)
		return
	c.charge = KnightCharge.NONE
	var rise := s.dragon_pos.y - c.position.y
	if in_reach(c, to.length(), rise, s.dragon_length):
		c.state = Creature.State.ATTACK
		c.want_speed = 0.0
		if to != Vector3.ZERO:
			c.want_dir = to.normalized()
		return
	c.state = Creature.State.CHASE
	c.want_dir = route(c, s.castle, s.dragon_pos)
	c.want_speed = c.def.walk_speed * 1.5 if c.tired > 0.0 else c.def.run_speed


## A raider (docs/design/raids.md, "March and attack"): fights a target
## the senses picked (FaunaSim: the nest's eggs and young first, then its
## mate, then its players; a dragon right by it), else marches to the nest
## (out of its castle's gate first) and waits there; going home, it marches
## back into its castle's courtyard (RaidService folds it back).
static func _raid(c: Creature, s: CreatureSenses, seen: bool, dt: float) -> void:
	if _to_tree(c, s):
		return
	if seen and not c.raid_home:
		_fight(c, s, dt)
		return
	c.charge = KnightCharge.NONE
	c.target = 0
	var to := c.raid_to
	if c.raid_home:
		to = s.castle.centre if s.castle != null else c.home
	# On foot at a run; a rider at a canter (MountRules: half a gallop), so
	# the party keeps somewhat together.
	var pace := c.def.run_speed * (0.5 if c.mount_id != 0 else 1.0)
	if c.tired > 0.0:
		pace = c.def.walk_speed * 1.5
	if c.raid == GarrisonService.RECRUIT:
		pace = c.def.walk_speed  # a recruit walks up from its farm
	c.state = Creature.State.PATROL
	# A sally marches along the road between its castle and the farm.
	if RoadFollow.march(c, s.castle, pace):
		return
	var flat := Vector2(to.x - c.position.x, to.z - c.position.z).length()
	var there := SallyRules.AT_FARM if SallyRules.is_sally(c.raid) else RaidRules.AT_NEST
	if not c.raid_home and flat < there:
		c.state = Creature.State.ALERT
		c.want_speed = 0.0
		return
	c.want_dir = route(c, s.castle, to)
	c.want_speed = pace


## A raider whose goal is up an ancient tree (`s.climb_from`): runs to the
## trunk's foot and starts climbing (CreatureMotion climbs it). Returns
## whether it did either. Archers do not climb.
static func _to_tree(c: Creature, s: CreatureSenses) -> bool:
	if s.climb_from == Vector3.INF or (c.def as HumanDef).missile_def() != null:
		return false
	c.charge = KnightCharge.NONE
	var to := Vector3(s.climb_from.x - c.position.x, 0.0, s.climb_from.z - c.position.z)
	if to.length() <= ClimbRules.NPC_AT_FOOT:
		c.climbing = true
		c.state = Creature.State.PATROL
		c.want_speed = 0.0
		return true
	c.state = Creature.State.PATROL
	c.want_dir = route(c, s.castle, s.climb_from) if to.length() > 8.0 else to.normalized()
	c.want_speed = c.def.run_speed if c.tired <= 0.0 else c.def.walk_speed * 1.5
	return true


## A crewman stays at his siege engine's side, facing the dragon, unless it
## comes within CREW_DEFEND of the engine (then he fights). Returns false
## when it is not crew (or the engine is gone: then it no longer is).
static func _crew(c: Creature, s: CreatureSenses, seen: bool) -> bool:
	if c.post_of == 0:
		return false
	if s.post_pos == Vector3.INF:
		c.post_of = 0
		return false
	if seen and Vector2(s.dragon_pos.x - s.post_pos.x, s.dragon_pos.z - s.post_pos.z).length() < SiegeBrain.CREW_DEFEND:
		return false
	var spot := SiegeBrain.crew_spot(s.post_pos, s.post_yaw, c.id % 2)
	var to := Vector3(spot.x - c.position.x, 0.0, spot.z - c.position.z)
	c.target = -s.dragon_id if seen else 0
	if to.length() > ARRIVED and not c.blocked:
		c.state = Creature.State.PATROL
		c.want_dir = route(c, s.castle, spot)
		c.want_speed = c.def.run_speed if seen else c.def.walk_speed
		return true
	c.blocked = false
	c.want_speed = 0.0
	c.state = Creature.State.ALERT if seen else Creature.State.IDLE
	var look := (s.dragon_pos if seen else s.post_pos + Vector3(-sin(s.post_yaw), 0.0, -cos(s.post_yaw)) * 10.0) - c.position
	look.y = 0.0
	if look != Vector3.ZERO:
		c.want_dir = look.normalized()
	return true


## An archer that sees a dragon: the knife within reach; shoot within range
## (standing, facing it); out of range, wait on its wall or close in from
## the yard.
static func _archer(c: Creature, s: CreatureSenses, ab: AbilityDef, to: Vector3) -> void:
	var h := c.def as HumanDef
	var face := to.normalized() if to != Vector3.ZERO else c.forward()
	if in_reach(c, to.length(), s.dragon_pos.y - c.position.y, s.dragon_length):
		c.state = Creature.State.ATTACK
		c.want_speed = 0.0
		c.want_dir = face
		return
	var centre := s.dragon_centre if s.dragon_centre != Vector3.INF else s.dragon_pos
	if c.mount_id != 0 and s.castle != null and s.castle.covers(c.position.x, c.position.z) \
			and not s.castle.covers(s.dragon_pos.x, s.dragon_pos.z):
		# A horse archer rides out of the gate first (no shooting into the walls).
		c.state = Creature.State.CHASE
		c.want_dir = route(c, s.castle, s.dragon_pos)
		c.want_speed = c.def.run_speed
		return
	if ArcherAim.in_range(ab, h, ArcherAim.release_point(c), centre):
		if c.state != Creature.State.SHOOT:
			# Nock and draw before the first arrow.
			c.attack_cooldown = maxf(c.attack_cooldown, ab.cooldown * DRAW_SHARE)
		c.state = Creature.State.SHOOT
		c.want_speed = 0.0
		c.want_dir = face
		return
	if on_wall(c, s.castle):
		c.state = Creature.State.ALERT
		c.want_speed = 0.0
		c.want_dir = face
		return
	c.state = Creature.State.CHASE
	c.want_dir = route(c, s.castle, s.dragon_pos)
	c.want_speed = c.def.walk_speed * 1.5 if c.tired > 0.0 else c.def.run_speed


## Whether it is posted on a wall of `castle` (its home is up on it).
static func on_wall(c: Creature, castle: CastleSite) -> bool:
	return castle != null and CastleGround.stand(castle, c.home.x, c.home.z, -INF) > castle.base + 1.0


## Heard a shout: run to where the dragon was seen (one on a wall turns to
## look that way and stays).
static func _answer_alarm(c: Creature, s: CreatureSenses) -> void:
	var to := Vector3(c.alarm_pos.x - c.position.x, 0.0, c.alarm_pos.z - c.position.z)
	c.target = -c.alarm_id
	if on_wall(c, s.castle):
		c.state = Creature.State.ALERT
		c.want_speed = 0.0
		if to != Vector3.ZERO:
			c.want_dir = to.normalized()
		return
	if to.length() < 3.0:
		c.state = Creature.State.ALERT
		c.want_speed = 0.0
		return
	c.state = Creature.State.CHASE
	c.want_dir = route(c, s.castle, c.alarm_pos)
	c.want_speed = c.def.run_speed


static func _flee(c: Creature, s: CreatureSenses, h: HumanDef) -> void:
	c.charge = KnightCharge.NONE
	if c.state != Creature.State.FLEE:
		c.state = Creature.State.FLEE
		c.timer = CALM_SECONDS
		c.target = 0
		c.shouted = false
	if s.dragon_dist < h.calm_distance:
		c.timer = CALM_SECONDS
	elif c.timer <= 0.0:
		_start_patrol(c)
		return
	var away := Vector3(c.position.x - s.dragon_pos.x, 0.0, c.position.z - s.dragon_pos.z)
	if s.dragon_dist == INF or away == Vector3.ZERO:
		away = c.forward()
	var goal := c.position + away.normalized() * 30.0
	if s.castle != null and s.castle.covers(c.position.x, c.position.z):
		# Out through the gate, whatever is behind it.
		goal = gate_point(s.castle, 30.0)
	var dir := route(c, s.castle, goal)
	if c.blocked:
		dir = dir.rotated(Vector3.UP, PI * 0.5 * (1.0 if c.id % 2 == 0 else -1.0))
	c.want_dir = dir
	c.want_speed = c.def.walk_speed * 1.5 if c.tired > 0.0 else c.def.run_speed


static func _start_patrol(c: Creature) -> void:
	c.charge = KnightCharge.NONE
	c.state = Creature.State.PATROL
	c.target = 0
	c.goal = Vector3.INF
	c.timer = 0.0
	c.want_speed = 0.0


## Walks from courtyard spot to spot (or about its home without a castle),
## pausing at each.
static func _patrol(c: Creature, s: CreatureSenses) -> void:
	if c.state != Creature.State.PATROL and c.state != Creature.State.IDLE:
		_start_patrol(c)
	if c.goal != Vector3.INF:
		var to := Vector3(c.goal.x - c.position.x, 0.0, c.goal.z - c.position.z)
		if to.length() < ARRIVED or c.blocked:
			c.goal = Vector3.INF
			c.blocked = false
			c.state = Creature.State.IDLE
			c.want_speed = 0.0
			c.timer = c.rng.randf_range(PAUSE_MIN, PAUSE_MAX)
			return
		c.state = Creature.State.PATROL
		c.want_dir = route(c, s.castle, c.goal)
		c.want_speed = c.def.walk_speed
		if c.mount_id != 0 and to.length() > RIDE_HOME:
			c.want_speed = c.def.run_speed * 0.5  # a canter home
		return
	if c.timer > 0.0:
		return
	c.goal = next_spot(c, s.castle)
	c.state = Creature.State.PATROL
	c.want_speed = c.def.walk_speed


## The next place to walk to: a courtyard spot of its castle (one within
## reach of its home if it lives outside), or somewhere near home.
static func next_spot(c: Creature, castle: CastleSite) -> Vector3:
	if on_wall(c, castle):
		# Posted on a wall: keeps to its piece (a step off is blocked).
		var b := c.rng.randf() * TAU
		return c.home + Vector3(-sin(b), 0.0, -cos(b)) * c.rng.randf_range(0.5, WALL_WANDER)
	if castle != null and castle.covers(c.home.x, c.home.z):
		var spots := castle.layout().spots
		if not spots.is_empty():
			var local := spots[c.rng.randi() % spots.size()]
			var p := castle.transform() * local
			return Vector3(p.x, castle.base, p.z)
	var a := c.rng.randf() * TAU
	var r := c.rng.randf_range(2.0, WANDER)
	return c.home + Vector3(-sin(a), 0.0, -cos(a)) * r


## The way out of the gate in the world, `beyond` m past the ramp's foot.
static func gate_point(castle: CastleSite, beyond: float) -> Vector3:
	var l := castle.layout()
	var ramp := CastleGround.ramp_size(castle).x
	var local := l.gate + l.gate_out * (castle.def.tower_size * 0.5 + ramp + beyond)
	return castle.transform() * local


## Flat direction to walk from where it is toward `to`: straight, or by
## the gate when one of the two is inside the castle and the other is not.
static func route(c: Creature, castle: CastleSite, to: Vector3) -> Vector3:
	var goal := to
	if castle != null:
		var inside := castle.covers(c.position.x, c.position.z)
		if inside != castle.covers(to.x, to.z):
			goal = _gate_waypoint(c, castle, inside)
		elif not inside:
			goal = round_walls(castle, c.position, to)
	var dir := Vector3(goal.x - c.position.x, 0.0, goal.z - c.position.z)
	dir = dir.normalized() if dir != Vector3.ZERO else c.forward()
	if c.mount_id != 0 and c.blocked:
		# A horse cannot step round the stone as a man does: it turns along
		# it (either way, or back out of a corner) until the way is clear.
		dir = dir.rotated(Vector3.UP, [PI * 0.5, -PI * 0.5, PI * 0.8, -PI * 0.8][c.rng.randi() % 4])
	elif c.raid != 0 and c.blocked and (castle == null or not castle.covers(c.position.x, c.position.z)):
		# A raider far from home walks along a steep bank or water's edge
		# until it can go on, trying the other side after every
		# DETOUR_SECONDS blocked (`zigzag` counts them; a human never zigzags).
		c.zigzag += CreatureBrain.THINK_INTERVAL
		var side := 1.0 if (c.id + int(c.zigzag / DETOUR_SECONDS)) % 2 == 0 else -1.0
		dir = dir.rotated(Vector3.UP, PI * 0.5 * side)
	return dir


## How far out from the walls (m) a human walks round its castle.
const ROUND_MARGIN := 6.0


## Outside the castle, from `from` toward `to` (also outside): `to` when the
## straight way misses the walls, else the corner (ROUND_MARGIN out) to walk
## to first, by the shorter way round. Without it a human just out of the
## gate with its goal behind the castle turned back in through the gate.
static func round_walls(castle: CastleSite, from: Vector3, to: Vector3) -> Vector3:
	var inv := castle.transform().affine_inverse()
	var p := inv * from
	var g := inv * to
	var a := Vector2(p.x, p.z)
	var b := Vector2(g.x, g.z)
	var wall := castle.footprint * 0.5 + 0.5
	if not segment_hits_square(a, b, wall):
		return to
	var h := castle.footprint * 0.5 + ROUND_MARGIN
	var best := to
	var best_d := INF
	for corner: Vector2 in [Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)]:
		if a.distance_to(corner) < 2.0 or segment_hits_square(a, corner, wall):
			continue
		var d := a.distance_to(corner) + corner.distance_to(b)
		if d < best_d:
			best_d = d
			best = castle.transform() * Vector3(corner.x, 0.0, corner.y)
	best.y = to.y
	return best


## Whether the segment a-b passes through the square |x|, |y| < `half`
## (slab test).
static func segment_hits_square(a: Vector2, b: Vector2, half: float) -> bool:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	for axis in 2:
		var s := a[axis]
		var v := d[axis]
		if absf(v) < 1e-6:
			if absf(s) >= half:
				return false
			continue
		var ta := (-half - s) / v
		var tb := (half - s) / v
		t0 = maxf(t0, minf(ta, tb))
		t1 = minf(t1, maxf(ta, tb))
		if t0 >= t1:
			return false
	return true


## Leaving (inside): first to the yard side of the gate, then through and
## down the ramp. Coming in: to the ramp's foot, then up and through.
static func _gate_waypoint(c: Creature, castle: CastleSite, inside: bool) -> Vector3:
	var l := castle.layout()
	var xf := castle.transform()
	var local := xf.affine_inverse() * c.position
	local.y = 0.0
	var depth := castle.def.tower_size * 0.5
	var ramp := CastleGround.ramp_size(castle).x
	var lane := absf((local - l.gate).dot(Vector3(absf(l.gate_out.z), 0.0, absf(l.gate_out.x)))) < castle.def.gate_width * 0.5 - 0.4
	var out := (local - l.gate).dot(l.gate_out)  # metres out from the gate's middle line
	var yard := l.gate - l.gate_out * (depth + 2.0)
	var foot := l.gate + l.gate_out * (depth + ramp + 1.5)
	var target: Vector3
	if inside:
		target = foot if lane and out > -depth - 2.5 else yard
		if target == yard and c.mount_id != 0:
			target = around(l, local, yard)
	else:
		target = yard if lane and out < depth + ramp + 2.5 else foot
	return xf * target


## A horse cannot squeeze round the keep: from `from` toward `to` (castle
## frame) the way is straight when clear, else by the courtyard spot that
## both see clear (the shortest way of those; none: straight).
static func around(l: CastleLayout, from: Vector3, to: Vector3) -> Vector3:
	if TameBrain.clear_run(l, from, to):
		return to
	var best := to
	var best_d := INF
	for spot in l.spots:
		var d := from.distance_to(spot) + spot.distance_to(to)
		if d < best_d and from.distance_to(spot) > 1.0 and TameBrain.clear_run(l, from, spot) and TameBrain.clear_run(l, spot, to):
			best = spot
			best_d = d
	return best

class_name TameBrain
extends RefCounted
## A castle's tame animal (a stable horse: `Creature.castle` set, not a
## human): it stands and wanders between the stable's stalls; frightened (a
## dragon or predator it sees, its herd's alarm, or a hit) it runs to the
## courtyard spot farthest from the danger and waits there facing away. It
## never runs out of the castle. Plain rules like CreatureBrain's.
## See docs/design/horses.md, "Tame horses".

## Frightened, it runs no faster (m/s) than this times its distance to the
## spot it runs to (a courtyard is small), down to its walking speed.
const CLOSE_IN := 1.5
## Close enough (m) to a spot it walks or runs to.
const ARRIVE := 1.5
## Chance that an idle spell is spent grazing where it stands.
const GRAZE_CHANCE := 0.55
## Running for refuge: the straight run is checked every RUN_STEP m to keep
## RUN_CLEARANCE m from the stone; it keeps its refuge unless one more than
## REFUGE_SLACK m farther from the danger opens.
const RUN_STEP := 1.0
const RUN_CLEARANCE := 0.8
const REFUGE_SLACK := 8.0
## Every stall past the stable's spots stands this far (m) beside one.
const STALL_SHIFT := Vector3(1.2, 0.0, 0.0)


## The `n`th horse's stall at a castle laid out as `l` (castle frame).
static func stall(l: CastleLayout, n: int) -> Vector3:
	var k := l.stable_spots.size()
	if k == 0:
		return Vector3.ZERO
	return l.stable_spots[n % k] + STALL_SHIFT * float(n / k)


## One decision; `s.castle` is its castle.
static func think(c: Creature, s: CreatureSenses, _dt: float) -> void:
	var threat := danger(c, s)
	if threat != Vector3.INF:
		_shy(c, s.castle, threat)
		return
	if c.state == Creature.State.FLEE:
		c.state = Creature.State.IDLE
		c.timer = 0.0
		c.goal = Vector3.INF
	_idle(c, s.castle)


## Where the danger it runs from is (INF: none): a hit while scared, a
## threat it sees within its flee distance (calm distance while running),
## else its herd's alarm. Records what it saw itself (`spooked_by`).
static func danger(c: Creature, s: CreatureSenses) -> Vector3:
	if c.scared > 0.0 and c.effects.hit_from != Vector3.INF:
		c.spooked_by = c.effects.hit_from
		return c.effects.hit_from
	var threat := s.threat()
	var fleeing := c.state == Creature.State.FLEE
	if float(threat[1]) < (c.def.calm_distance if fleeing else c.def.flee_distance):
		c.spooked_by = threat[0]
		return threat[0]
	c.spooked_by = Vector3.INF
	if c.def.herd and s.herd_alarm != Vector3.INF:
		return s.herd_alarm
	return Vector3.INF


## The courtyard spot of `castle` farthest from `from` (world) that can be
## run to in a straight line from `start` (no keep or tower in the way;
## INF: any). With no clear one, the farthest.
static func refuge(castle: CastleSite, from: Vector3, start: Vector3 = Vector3.INF) -> Vector3:
	var xf := castle.transform()
	var l := castle.layout()
	var order: Array = []  # [distance, local spot]
	for local in l.spots:
		var p := xf * local
		order.append([Vector2(p.x - from.x, p.z - from.z).length(), local])
	if order.is_empty():
		return castle.centre
	order.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	var pick: Vector3 = order[0][1]
	if start != Vector3.INF:
		var here := xf.affine_inverse() * start
		for e: Array in order:
			if clear_run(l, here, e[1]):
				pick = e[1]
				break
	var w := xf * pick
	return Vector3(w.x, castle.base, w.z)


## Whether a straight run between two courtyard points (castle frame) keeps
## clear of the stone (by RUN_CLEARANCE m).
static func clear_run(l: CastleLayout, a: Vector3, b: Vector3) -> bool:
	var flat := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var n := maxi(ceili(flat.length() / RUN_STEP), 1)
	for i in range(1, n + 1):
		var p := a + flat * (float(i) / float(n))
		if l.is_solid(Vector3(p.x, 0.5, p.z), RUN_CLEARANCE):
			return false
	return true


static func _shy(c: Creature, castle: CastleSite, threat: Vector3) -> void:
	var was := c.state == Creature.State.FLEE
	c.state = Creature.State.FLEE
	c.target = 0
	# A new refuge when it starts, is blocked, or a much farther spot opened.
	var best := refuge(castle, threat)
	var flat := func(p: Vector3) -> float: return Vector2(p.x - threat.x, p.z - threat.z).length()
	if not was or c.goal == Vector3.INF or c.blocked or float(flat.call(c.goal)) < float(flat.call(best)) - REFUGE_SLACK:
		c.goal = refuge(castle, threat, c.position)
		c.blocked = false
	var to := Vector3(c.goal.x - c.position.x, 0.0, c.goal.z - c.position.z)
	var away := Vector3(c.position.x - threat.x, 0.0, c.position.z - threat.z).normalized()
	if to.length() <= ARRIVE:
		# There: stand, facing away from it.
		c.want_speed = 0.0
		if away != Vector3.ZERO:
			c.want_dir = away
		return
	c.want_dir = HumanBrain.route(c, castle, c.goal)
	c.want_speed = clampf(to.length() * CLOSE_IN, c.def.walk_speed, c.def.run_speed)


## Grazing at its stall, now and then walking to another of the stable's.
static func _idle(c: Creature, castle: CastleSite) -> void:
	if c.goal != Vector3.INF:
		var to := Vector3(c.goal.x - c.position.x, 0.0, c.goal.z - c.position.z)
		if to.length() > ARRIVE and c.timer > 0.0:
			c.state = Creature.State.WANDER
			c.want_dir = HumanBrain.route(c, castle, c.goal)
			c.want_speed = c.def.walk_speed
			return
		c.goal = Vector3.INF
		c.timer = 0.0
	if c.timer > 0.0:
		return
	if c.rng.randf() < GRAZE_CHANCE:
		c.state = Creature.State.GRAZE
		c.want_speed = 0.0
		c.timer = c.rng.randf_range(4.0, 10.0)
		return
	var l := castle.layout()
	var local := stall(l, c.rng.randi_range(0, maxi(l.stable_spots.size() - 1, 0))) if not l.stable_spots.is_empty() else Vector3.ZERO
	var p := castle.transform() * local
	c.goal = Vector3(p.x, castle.base, p.z)
	c.state = Creature.State.WANDER
	c.timer = c.rng.randf_range(6.0, 12.0)
	c.want_dir = HumanBrain.route(c, castle, c.goal)
	c.want_speed = c.def.walk_speed

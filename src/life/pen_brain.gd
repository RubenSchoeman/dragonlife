class_name PenBrain
extends RefCounted
## A farm animal in its pen (`Creature.farm` set): it grazes and now and
## then walks to another spot of its pen; frightened (a dragon or predator
## it sees, a hit, or a pen-mate's alarm: a pen is one herd) it runs to the
## pen spot farthest from the danger and stands there facing away. Prey (a
## chicken) scatter: they keep picking one of the far spots. A pen has no
## inner walls, so every run is straight. Plain rules like TameBrain's.
## See docs/design/farms.md, "Phase 25".

## Frightened, it runs no faster (m/s) than this times its distance to the
## spot it runs to, down to its walking speed (a pen is small).
const CLOSE_IN := 1.5
## Close enough (m) to a spot it walks or runs to.
const ARRIVE := 0.6
## Chance that an idle spell is spent grazing where it stands.
const GRAZE_CHANCE := 0.6
## Prey pick among this many of the farthest spots, again every SCATTER_EVERY s.
const SCATTER_SPOTS := 4
const SCATTER_EVERY := 1.2
## It keeps its refuge unless one this much farther (m) from the danger opens.
const REFUGE_SLACK := 2.0


## One decision; `s.farm` is its farm.
static func think(c: Creature, s: CreatureSenses, _dt: float) -> void:
	var pen := pen_of(c, s.farm)
	if pen == null:
		return
	var threat := danger(c, s)
	if threat != Vector3.INF:
		_shy(c, s.farm, pen, threat)
		return
	if c.state == Creature.State.FLEE:
		c.state = Creature.State.IDLE
		c.timer = 0.0
		c.goal = Vector3.INF
	_idle(c, s.farm, pen)


## Its pen at `farm` (null: none).
static func pen_of(c: Creature, farm: FarmSite) -> FarmPen:
	if farm == null or farm.layout() == null:
		return null
	var pens := farm.layout().pens
	return pens[c.pen] if c.pen >= 0 and c.pen < pens.size() else null


## Spot `local` (farm frame) of `farm` in the world, on the terrace.
static func world_spot(farm: FarmSite, local: Vector3) -> Vector3:
	var p := farm.transform() * local
	return Vector3(p.x, farm.base, p.z)


## Where the danger it runs from is (INF: none): a hit while scared, a
## threat it sees within its flee distance (calm distance while running),
## else its pen-mates' alarm. Records what it saw itself (`spooked_by`).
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
	return s.herd_alarm


## The pen spots (world) ordered farthest from `from` first.
static func far_spots(farm: FarmSite, pen: FarmPen, from: Vector3) -> Array[Vector3]:
	var order: Array = []
	for local in pen.spots:
		var p := world_spot(farm, local)
		order.append([Vector2(p.x - from.x, p.z - from.z).length(), p])
	order.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	var out: Array[Vector3] = []
	for e: Array in order:
		out.append(e[1])
	return out


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _shy(c: Creature, farm: FarmSite, pen: FarmPen, threat: Vector3) -> void:
	var was := c.state == Creature.State.FLEE
	c.state = Creature.State.FLEE
	c.target = 0
	var spots := far_spots(farm, pen, threat)
	if spots.is_empty():
		return
	if c.def.behaviour == FaunaDef.PREY:
		# Scatter: a new far spot now and then, whoever else is there.
		if not was or c.goal == Vector3.INF or c.timer <= 0.0:
			c.goal = spots[c.rng.randi_range(0, mini(SCATTER_SPOTS, spots.size()) - 1)]
			c.timer = SCATTER_EVERY * c.rng.randf_range(0.7, 1.3)
	elif not was or c.goal == Vector3.INF or c.blocked or _flat(c.goal, threat) < _flat(spots[0], threat) - REFUGE_SLACK:
		c.goal = spots[0]
		c.blocked = false
	var to := Vector3(c.goal.x - c.position.x, 0.0, c.goal.z - c.position.z)
	var away := Vector3(c.position.x - threat.x, 0.0, c.position.z - threat.z).normalized()
	if to.length() <= ARRIVE:
		c.want_speed = 0.0
		if away != Vector3.ZERO:
			c.want_dir = away
		return
	c.want_dir = to.normalized()
	c.want_speed = clampf(to.length() * CLOSE_IN, c.def.walk_speed, c.def.run_speed)


## Grazing where it stands, now and then walking to another spot of its pen.
static func _idle(c: Creature, farm: FarmSite, pen: FarmPen) -> void:
	if c.goal != Vector3.INF:
		var to := Vector3(c.goal.x - c.position.x, 0.0, c.goal.z - c.position.z)
		if to.length() > ARRIVE and c.timer > 0.0 and not c.blocked:
			c.state = Creature.State.WANDER
			c.want_dir = to.normalized()
			c.want_speed = c.def.walk_speed
			return
		c.goal = Vector3.INF
		c.blocked = false
		c.timer = 0.0
	if c.timer > 0.0:
		return
	if c.rng.randf() < GRAZE_CHANCE or pen.spots.is_empty():
		c.state = Creature.State.GRAZE
		c.want_speed = 0.0
		c.timer = c.rng.randf_range(4.0, 12.0)
		return
	c.goal = world_spot(farm, pen.spots[c.rng.randi_range(0, pen.spots.size() - 1)])
	c.state = Creature.State.WANDER
	c.timer = c.rng.randf_range(6.0, 12.0)
	var to := Vector3(c.goal.x - c.position.x, 0.0, c.goal.z - c.position.z)
	c.want_dir = to.normalized() if to.length() > 0.01 else c.forward()
	c.want_speed = c.def.walk_speed

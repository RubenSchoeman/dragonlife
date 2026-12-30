class_name KnightCharge
extends RefCounted
## A mounted human with a lance (`HumanDef.charges()`) charges a dragon:
## it rides off to `charge_run_up` if it is closer, wheels round, gallops
## at it and strikes once as it passes (FaunaSim checks the strike each
## step: `hits`), rides on through, wheels in a wide turn and charges
## again. A dragon in the air above lance reach is not charged: the knight
## waits below it. Plain rules, called by HumanBrain at 4/s.
## See docs/design/humans.md, "Charge, shield and sword".

## Phases (`Creature.charge`).
const NONE := 0
const RUN_UP := 1
const CHARGE := 2
const PASS := 3
const WHEEL := 4
## After the pass it rides on until this far (m) from the dragon.
const PASS_DISTANCE := 20.0
## Wheeling round, it turns no faster (rad/s): a wide turn (~12 m across at a gallop).
const WHEEL_RATE := 1.2
## Charging, it follows a dodging dragon no faster than this (rad/s).
const CHARGE_RATE := 0.8
## It charges once it faces within this (rad) of the dragon.
const AIM := 0.35
## Riding off, it bends away by this (rad) so it turns round on a curve.
const RUN_UP_BEND := 0.5
## A strike lands only on a dragon within this (rad) of straight ahead.
const LANCE_ARC := 0.8
## Waiting under a flying dragon: canter until this close (m), then walk.
const UNDER := 15.0


## Whether `c` charges the dragon in `s` now: mounted with a lance, and
## neither it nor the dragon within a castle's walls (no room to gallop
## there: it thrusts as a rider does).
static func applies(c: Creature, s: CreatureSenses) -> bool:
	if c.mount_id == 0 or not (c.def as HumanDef).charges():
		return false
	return s.castle == null or not (s.castle.covers(c.position.x, c.position.z) or s.castle.covers(s.dragon_pos.x, s.dragon_pos.z))


## One decision for a charging knight `c` that sees the dragon in `s`
## (its wishes go to its horse: MountRules.command); `dt`: seconds since
## the last.
static func think(c: Creature, s: CreatureSenses, dt: float) -> void:
	var h := c.def as HumanDef
	var to := Vector3(s.dragon_pos.x - c.position.x, 0.0, s.dragon_pos.z - c.position.z)
	var dist := to.length()
	var dir := to / dist if dist > 0.001 else c.forward()
	var fwd := c.forward()
	c.state = Creature.State.CHASE
	c.want_speed = h.run_speed
	if s.dragon_pos.y - c.position.y > HumanBrain.STRIKE_HEIGHT:
		# Over the lance: wait below it; charge when it comes down.
		c.charge = RUN_UP
		c.want_dir = dir
		c.want_speed = h.run_speed * MountRules.CANTER if dist > UNDER else h.walk_speed
		return
	if c.charge == NONE:
		c.charge = RUN_UP if dist < h.charge_run_up else CHARGE
	match c.charge:
		RUN_UP:
			if dist >= h.charge_run_up:
				c.charge = WHEEL
			else:
				c.want_dir = (-dir).rotated(Vector3.UP, RUN_UP_BEND * side(c))
				return
		PASS:
			if dist >= PASS_DISTANCE:
				c.charge = WHEEL
			else:
				c.want_dir = fwd
				return
	if c.charge == WHEEL:
		if absf(fwd.signed_angle_to(dir, Vector3.UP)) <= AIM:
			c.charge = CHARGE
		elif inside_turn(c.position, fwd, c.speed, s.dragon_pos):
			# It would circle the dragon for ever: ride off and come again.
			c.charge = RUN_UP
			c.want_dir = (-dir).rotated(Vector3.UP, RUN_UP_BEND * side(c))
			return
		else:
			c.want_dir = turn(fwd, dir, WHEEL_RATE * dt)
			return
	# CHARGE: straight at it; past it (it is behind) without a strike = a miss.
	if fwd.dot(to) < 0.0 and dist < PASS_DISTANCE:
		c.charge = PASS
		c.want_dir = fwd
		return
	c.want_dir = turn(fwd, dir, CHARGE_RATE * dt)


## Whether `target` is inside the circle a knight at `pos` heading `fwd`
## (flat) at `speed` wheels round toward it (radius speed / WHEEL_RATE): wheeling on, it would never face it.
static func inside_turn(pos: Vector3, fwd: Vector3, speed: float, target: Vector3) -> bool:
	var to := Vector3(target.x - pos.x, 0.0, target.z - pos.z)
	var a := fwd.signed_angle_to(to, Vector3.UP)
	if absf(a) <= AIM:
		return false
	var r := maxf(speed, 0.0) / WHEEL_RATE
	var centre := Vector3(pos.x, 0.0, pos.z) + fwd.rotated(Vector3.UP, signf(a) * PI / 2.0).normalized() * r
	return centre.distance_to(Vector3(target.x, 0.0, target.z)) < r


## Which way (+1 / −1) it bends its run-up (by its id: knights split up).
static func side(c: Creature) -> float:
	return 1.0 if c.id % 2 == 0 else -1.0


## `from` turned toward `to` (both flat) by at most `max_angle` rad.
static func turn(from: Vector3, to: Vector3, max_angle: float) -> Vector3:
	var a := from.signed_angle_to(to, Vector3.UP)
	return from.rotated(Vector3.UP, clampf(a, -max_angle, max_angle)).normalized()


## Whether the charging knight `c` (moving at `c.speed`) strikes the dragon
## at `pos` (`length` m long) now: in the CHARGE phase, at speed, within the
## lance's reach (HumanBrain.in_reach from the saddle) and ahead of it.
static func hits(c: Creature, pos: Vector3, length: float) -> bool:
	var h := c.def as HumanDef
	if c.charge != CHARGE or c.speed < h.charge_min_speed:
		return false
	var to := Vector3(pos.x - c.position.x, 0.0, pos.z - c.position.z)
	if to.length() > 0.001 and c.forward().angle_to(to) > LANCE_ARC:
		return false
	return HumanBrain.in_reach(c, to.length(), pos.y - c.position.y, length)


## Damage of a strike at `speed` (m/s) on a horse whose full gallop is `gallop`.
static func strike_damage(h: HumanDef, speed: float, gallop: float) -> float:
	return h.charge_damage * clampf(speed / maxf(gallop, 0.1), 0.0, 1.0)

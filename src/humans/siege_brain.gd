class_name SiegeBrain
extends RefCounted
## Decides what a siege engine does: with a crewman at his post it turns to
## the nearest dragon within its range and winds up; FaunaSim throws when
## the wind-up is over and it faces the dragon. Without crew, or with no
## dragon in range, it stands. Also where its crew stand, and the arm's
## swing over one throw (drawn by CreatureView). Plain rules, called by
## CreatureBrain.think for behaviour `siege`. See docs/design/siege.md,
## "Catapults".

## It throws only facing the dragon within this angle (rad).
const AIM_CONE := 0.2
## Not yet facing it when the wind-up is over: look again this soon (s).
const RETRY := 0.5
## Crewmen stand this far (m) to each side of its middle and this far behind
## it (toward the courtyard: catapults face out of the castle).
const CREW_SIDE := 1.3
const CREW_BACK := 3.2
## A crewman leaves his post to fight a dragon this near it (m).
const CREW_DEFEND := 14.0

## The arm over one throw cycle (0..1; the stone leaves at 0): it snaps up
## to the stop beam by THROW, is let down to REST by LOWERED, then cranked
## back to COCKED. Angles (rad) turn the arm (lying back along +Z) up.
const THROW := 0.04
const LOWERED := 0.2
const ARM_STOP := -1.85
const ARM_REST := -0.55
const ARM_COCKED := -0.06
## A new wind-up starts at this point of the cycle (the arm at rest).
const START := LOWERED


static func think(c: Creature, s: CreatureSenses, _dt: float) -> void:
	var sd := c.def as SiegeDef
	var ab := sd.missile_def()
	c.want_speed = 0.0
	if ab == null or s.crew_near <= 0 or s.dragon_dist == INF:
		_stand(c)
		return
	var centre := s.dragon_centre if s.dragon_centre != Vector3.INF else s.dragon_pos
	if not ArcherAim.in_range(ab, sd, ArcherAim.release_point(c), centre):
		_stand(c)
		return
	if c.state != Creature.State.SHOOT:
		# Wind up from rest.
		c.attack_cooldown = maxf(c.attack_cooldown, ab.cooldown * (1.0 - START))
	c.state = Creature.State.SHOOT
	c.target = -s.dragon_id
	var to := Vector3(centre.x - c.position.x, 0.0, centre.z - c.position.z)
	if to != Vector3.ZERO:
		c.want_dir = to.normalized()


static func _stand(c: Creature) -> void:
	c.state = Creature.State.IDLE
	c.target = 0
	c.want_dir = Vector3.ZERO


## Whether it faces `target` closely enough to throw.
static func facing(c: Creature, target: Vector3) -> bool:
	var to := Vector3(target.x - c.position.x, 0.0, target.z - c.position.z)
	return to == Vector3.ZERO or c.forward().angle_to(to) <= AIM_CONE


## Where crewman `side` (0 left, 1 right) of an engine at `pos` facing `yaw`
## stands.
static func crew_spot(pos: Vector3, yaw: float, side: int) -> Vector3:
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	return pos + right * CREW_SIDE * (1.0 if side == 1 else -1.0) - forward * CREW_BACK


## The arm's angle (rad) at point `t` of a throw cycle.
static func arm_angle(t: float) -> float:
	t = fposmod(t, 1.0)
	if t < THROW:
		var k := t / THROW
		return lerpf(ARM_COCKED, ARM_STOP, k * k)
	if t < LOWERED:
		return lerpf(ARM_STOP, ARM_REST, smoothstep(0.0, 1.0, (t - THROW) / (LOWERED - THROW)))
	return lerpf(ARM_REST, ARM_COCKED, (t - LOWERED) / (1.0 - LOWERED))

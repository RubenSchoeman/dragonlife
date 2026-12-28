class_name TailRules
extends RefCounted
## The tail sweep's plain rules (no nodes): where it swings from and what it
## reaches. See docs/design/tail_sweep.md.

## Anything this close (flat, m) to the hips is hit whatever its bearing.
const UNDER := 0.5
## Seconds a knock lasts (it fades to nothing over them).
const KNOCK_SECONDS := 0.35
## The knock's speed times the attacker's size over the target's, within
## these: a smaller target flies further, a much bigger one barely moves.
const KNOCK_MIN := 0.25
const KNOCK_MAX := 1.5
## A target under this share of the attacker's size is lifted a little.
const SMALL := 0.5
const LIFT := 0.25


## Where the sweep is measured from: the hips, the root of the tail.
static func hips(def: DragonDef, pos: Vector3, yaw: float) -> Vector3:
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	return pos + Vector3.UP * (def.leg_length + def.body_radius) - forward * (def.body_length * 0.5)


## True when a sweep from `hips` (dragon facing `yaw`) hits a body at
## `target` of `target_radius`: within `tail_reach` and inside the arc of
## `tail_arc` either side of straight backward (so behind and beside, not
## in front).
static func hits(def: DragonDef, hips_at: Vector3, yaw: float, target: Vector3, target_radius: float, slack: float = 0.0) -> bool:
	var to := target - hips_at
	if to.length() - target_radius > def.tail_reach + slack:
		return false
	var flat := Vector2(to.x, to.z)
	if flat.length() < UNDER:
		return true
	var backward := Vector2(sin(yaw), cos(yaw))
	return absf(backward.angle_to(flat)) <= def.tail_arc


## The levelled disc's share of the tail's reach.
const LEVEL_SHARE := 0.8


## The radius of the disc a sweep on the ground levels.
static func level_radius(def: DragonDef) -> float:
	return minf(def.tail_reach * LEVEL_SHARE, DigOp.MAX_RADIUS)


## The level op of a sweep by a dragon standing at `feet` (its origin, on
## the ground): a disc round it, flat at the height of its feet.
static func level_op(def: DragonDef, feet: Vector3) -> DigOp:
	return DigOp.level(feet, level_radius(def))


## Knock speed (m/s) of a sweep of `tail_knock` from an attacker of
## `attacker_size` on a target of `target_size` (any one measure of size,
## e.g. the radii blows are aimed at): full on its own size, more on
## smaller ones, less on bigger ones.
static func knock(tail_knock: float, attacker_size: float, target_size: float) -> float:
	if target_size <= 0.0:
		return tail_knock * KNOCK_MAX
	return tail_knock * clampf(attacker_size / target_size, KNOCK_MIN, KNOCK_MAX)


## The way a target at `target` is knocked: flat, away from the hips (sideways
## if right over them, to the side the dragon faces away from: backward);
## lifted a little when it is small (`target_size` under SMALL of
## `attacker_size`).
static func away(hips_at: Vector3, yaw: float, target: Vector3, attacker_size: float, target_size: float) -> Vector3:
	var flat := Vector3(target.x - hips_at.x, 0.0, target.z - hips_at.z)
	if flat.length() < 0.05:
		flat = Vector3(sin(yaw), 0.0, cos(yaw))
	var dir := flat.normalized()
	if target_size < attacker_size * SMALL:
		dir = (dir + Vector3.UP * LIFT).normalized()
	return dir

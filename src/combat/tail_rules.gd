class_name TailRules
extends RefCounted
## The tail sweep's plain rules (no nodes): where it swings from and what it
## reaches. See docs/design/tail_sweep.md.

## Anything this close (flat, m) to the hips is hit whatever its bearing.
const UNDER := 0.5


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

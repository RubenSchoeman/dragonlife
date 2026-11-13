class_name DigRules
extends RefCounted
## Rules for digging: where a bite goes, how often a dragon may bite, and
## what the server accepts. Numbers per dragon type are in DragonDef.
## See docs/design/digging.md.

## Nothing is dug below this height.
const MIN_Y := -300.0
## A bite's centre goes this far (× radius) past the aimed surface point.
const BITE_DEPTH := 0.2
## The server's copy of a remote dragon lags a little; reach gets this slack.
const REACH_SLACK := 2.0


## The point bites are measured from: the front of the chest.
static func chest(def: DragonDef, pos: Vector3, yaw: float) -> Vector3:
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	return pos + Vector3.UP * (def.leg_length + def.body_radius) + forward * (def.body_length * 0.5)


## Physics ticks between bites at this digging power (ratio, 1 = normal).
static func interval_ticks(def: DragonDef, power: float, tick_rate: int) -> int:
	var rate := maxf(def.dig_rate * power, 0.01)
	return maxi(1, roundi(float(tick_rate) / rate))


static func in_reach(def: DragonDef, from: Vector3, target: Vector3, slack: float = 0.0) -> bool:
	return from.distance_to(target) <= def.dig_reach + slack


## Server rate check. `ready_tick` is when the next bite is due; one bite
## of credit is allowed so bunched packets are not refused.
static func rate_ok(now: int, ready_tick: int, interval: int) -> bool:
	return now >= ready_tick - interval


## When the bite after one taken at `now` is due.
static func next_ready_tick(now: int, ready_tick: int, interval: int) -> int:
	return maxi(ready_tick, now) + interval


## The op for a bite aimed from `from` at the surface point `target`
## (`boost`: times the radius, an ability's dig boost).
static func bite(def: DragonDef, from: Vector3, target: Vector3, boost: float = 1.0) -> DigOp:
	var dir := (target - from).normalized()
	var radius := def.dig_radius * boost
	return DigOp.remove_sphere(target + dir * radius * BITE_DEPTH, radius)


## Whether there is anything to dig: voxel value at the target (negative =
## solid) must show ground within one bite radius.
static func has_ground(sdf_at_target: float, radius: float) -> bool:
	return sdf_at_target < radius


static func above_floor(op: DigOp) -> bool:
	return op.center.y - op.radius > MIN_Y

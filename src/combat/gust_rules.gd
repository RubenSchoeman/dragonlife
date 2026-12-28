class_name GustRules
extends RefCounted
## The wing gust's plain rules (no nodes): the cone of wind a downstroke
## blows in front of the dragon, how hard it pushes what is in it and what
## it knocks down. See docs/design/wing_gust.md.

## The cone points along the facing, pitched down this much (rad): a
## little on the ground, more in the air (a flier blows what is under it).
const PITCH_GROUND := 0.25
const PITCH_AIR := 0.7
## The cone's half-height (rad) round its pitched axis: wider than its
## half-width, so a big body standing close (its middle well over the
## chest's line) is still caught.
const VERTICAL := 0.7
## Anything this close (m) to the chest is in it whatever its bearing.
const UNDER := 1.0
## The push at the far end of the reach is this share of the push at the chest.
const FAR := 0.5
## The push times the attacker's size over the target's, within these.
const KNOCK_MIN := 0.25
const KNOCK_MAX := 1.5
## A target under this share of the attacker's size is knocked down (and
## lifted a little as it goes).
const DOWN_SHARE := 0.75
const LIFT := 0.3
## Seconds a push lasts (it fades to nothing over them).
const KNOCK_SECONDS := 0.5
## Knocked down for at least this long (s).
const DOWN_MIN := 0.8


## The cone's axis for a dragon facing `yaw`; `in_air`: pitched further down.
static func axis(yaw: float, in_air: bool) -> Vector3:
	var pitch := PITCH_AIR if in_air else PITCH_GROUND
	return Vector3(-sin(yaw) * cos(pitch), -sin(pitch), -cos(yaw) * cos(pitch))


## True when a gust from `chest` along `dir` (GustRules.axis) reaches a body
## at `target` of `target_radius`: within `gust_reach` of its near side,
## its bearing within `gust_arc` of the facing and its height within
## VERTICAL of the axis' pitch (both widened by the body's own size).
static func hits(def: DragonDef, chest: Vector3, dir: Vector3, target: Vector3, target_radius: float, slack: float = 0.0) -> bool:
	var to := target - chest
	var dist := to.length()
	if dist - target_radius > def.gust_reach + slack:
		return false
	if dist < UNDER + target_radius:
		return true
	var widen := asin(clampf(target_radius / dist, 0.0, 1.0))
	var flat := Vector2(to.x, to.z)
	var facing := Vector2(dir.x, dir.z)
	if flat.length() < 0.01 or facing.length() < 0.01:
		return false
	if absf(facing.angle_to(flat)) > def.gust_arc + widen:
		return false
	var rise := atan2(to.y, flat.length())
	var axis_rise := atan2(dir.y, facing.length())
	return absf(rise - axis_rise) <= VERTICAL + widen


## 1 at the chest falling to FAR at the reach (`dist` from the chest to the
## target's near side).
static func falloff(def: DragonDef, dist: float) -> float:
	var u := clampf(dist / maxf(def.gust_reach, 0.1), 0.0, 1.0)
	return lerpf(1.0, FAR, u)


## Push speed (m/s) on a target of `target_size` at `dist` (near side) from
## an attacker of `attacker_size` with `gust_knock`.
static func knock(def: DragonDef, dist: float, attacker_size: float, target_size: float) -> float:
	var ratio := KNOCK_MAX if target_size <= 0.0 else clampf(attacker_size / target_size, KNOCK_MIN, KNOCK_MAX)
	return def.gust_knock * falloff(def, dist) * ratio


## Whether a target of `target_size` is small enough to be knocked down.
static func knocks_down(attacker_size: float, target_size: float) -> bool:
	return target_size < attacker_size * DOWN_SHARE


## Seconds a target at `dist` (near side) is knocked down for.
static func down_seconds(def: DragonDef, dist: float) -> float:
	return maxf(def.gust_down * falloff(def, dist), DOWN_MIN)


## The way a target at `target` is blown: away from the chest, flat (along
## the facing if right under it), lifted a little when `down`.
static func away(chest: Vector3, yaw: float, target: Vector3, down: bool) -> Vector3:
	var flat := Vector3(target.x - chest.x, 0.0, target.z - chest.z)
	if flat.length() < 0.05:
		flat = Vector3(-sin(yaw), 0.0, -cos(yaw))
	var dir := flat.normalized()
	if down:
		dir = (dir + Vector3.UP * LIFT).normalized()
	return dir


## Distance (m) from the chest to a target's near side (0 when inside it).
static func gap(chest: Vector3, target: Vector3, target_radius: float) -> float:
	return maxf(chest.distance_to(target) - target_radius, 0.0)

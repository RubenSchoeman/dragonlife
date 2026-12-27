class_name DragonClimb
extends RefCounted
## How a dragon climbs: it grabs any surface steeper than the walkable
## slope when it walks or flies into it holding forward, crawls over it with
## the move keys, tops out where it becomes a floor, perches at a trunk's top
## and lets go with flap (push off) or descend (drop). Plain rules; the
## surface comes from Dragon._climb_surface as {gap, normal, out, at_y, top}
## (gap: metres past the body capsule's radius; top: where a plain trunk's
## wood ends, or INF). See docs/design/climbing.md.

## Surfaces whose normal points up less than this (y) are too steep to walk
## (the body's floor_max_angle, 55°): walls to climb...
const WALL_Y := 0.57
## ...and more than this, floors to stand on (tops a climb out).
const FLOOR_Y := 0.64
## Grabs a wall within this (m past the capsule)...
const GRAB := 0.8
## ...when the way it faces points this much into it (cosine)...
const FACE := 0.5
## ...with forward held at least this much.
const FORWARD := 0.3
## Held this far off the surface (m past the capsule), pulled toward it at
## PULL per second, at most PULL_MAX m/s.
const HOLD := 0.15
const PULL := 4.0
const PULL_MAX := 3.0
## Lets go when the surface is further than this (m past the capsule).
const LOSE := 1.8
## Seconds after letting go before it grabs again.
const COOLDOWN := 0.6
## Climb speed times this with sprint held.
const SPRINT := 1.6
## Pushing off with flap: out (m/s) and up (m/s).
const PUSH_OFF := 3.0
const PUSH_UP := 3.0
## Dropping with descend: out (m/s).
const DROP_OFF := 1.0
## Over a ledge: on into where the wall was (m/s), up as fast as rises the
## feet MANTLE_CLEAR (m) over the ledge, for at most MANTLE_TIME (s).
const MANTLE_IN := 3.0
const MANTLE_CLEAR := 0.3
const MANTLE_TIME := 0.8
## A plain trunk: climbs no higher than this under the top of its wood (m).
const PERCH := 0.5
## Plain trees' trunk radius, times their scale (as FloraFinder).
const TRUNK_RADIUS := 0.4
## The body never pitches further than this (rad) to lie on an overhang.
const MAX_PITCH := 2.0
## Below this speed (m/s) a climber is hanging still.
const HANG_SPEED := 0.3


## Whether the surface is worth looking for this tick: while climbing, and
## walking or flying with forward held.
static func wants_probe(mode: int, move: Vector2) -> bool:
	if mode == DragonMode.CLING:
		return true
	return (mode == DragonMode.GROUND or mode == DragonMode.AIR) and move.y > FORWARD


## Whether a dragon facing `facing` (flat) with `move` held grabs `surface`.
static func grabs(surface: Dictionary, facing: Vector3, move: Vector2) -> bool:
	if surface.is_empty() or move.y <= FORWARD or float(surface["gap"]) > GRAB:
		return false
	var n: Vector3 = surface["normal"]
	if n.y >= WALL_Y:
		return false
	var into := Vector3(-n.x, 0.0, -n.z)
	if into.length() < 0.2:
		return false  # a roof: reached only by climbing onto it
	var f := Vector3(facing.x, 0.0, facing.z)
	return f.length() > 0.01 and f.normalized().dot(into.normalized()) >= FACE


static func is_floor(surface: Dictionary) -> bool:
	return not surface.is_empty() and (surface["normal"] as Vector3).y > FLOOR_Y


static func lost(surface: Dictionary) -> bool:
	return surface.is_empty() or float(surface["gap"]) > LOSE


## "Up" along the surface: the world's up laid on it; under a roof, the way
## the dragon faces laid on it.
static func up_along(normal: Vector3, facing: Vector3) -> Vector3:
	var u := Vector3.UP - normal * normal.y
	if u.length() > 0.2:
		return u.normalized()
	var f := facing - normal * normal.dot(facing)
	return f.normalized() if f.length() > 0.01 else u.normalized()


## The climber's velocity: move.y up or down the surface, move.x across it,
## at `speed` (m/s), plus the pull to the held gap; never up past a trunk's
## perch.
static func velocity(surface: Dictionary, facing: Vector3, move: Vector2, speed: float) -> Vector3:
	var n: Vector3 = surface["normal"]
	var u := up_along(n, facing)
	var right := (-n).cross(u).normalized()
	var v := (u * move.y + right * move.x).limit_length(1.0) * speed
	var top := float(surface.get("top", INF))
	if v.y > 0.0 and float(surface.get("at_y", -INF)) >= top - PERCH:
		v -= u * (v.dot(u))  # perched: no higher
	var pull := clampf((float(surface["gap"]) - HOLD) * PULL, -PULL_MAX, PULL_MAX)
	return v - n * pull


## Where the dragon faces while climbing: into the surface (flat), or its
## old heading on a roof.
static func facing_of(normal: Vector3, old: Vector3) -> Vector3:
	var into := Vector3(-normal.x, 0.0, -normal.z)
	return into.normalized() if into.length() > 0.2 else old


## Letting go with flap: off the surface and up.
static func push_off(normal: Vector3) -> Vector3:
	return Vector3(normal.x, 0.0, normal.z).normalized() * PUSH_OFF + Vector3.UP * PUSH_UP


## Letting go with descend: a little off the surface.
static func drop(normal: Vector3) -> Vector3:
	var out := Vector3(normal.x, 0.0, normal.z)
	return out.normalized() * DROP_OFF if out.length() > 0.01 else Vector3.ZERO


## Over a ledge `rise` m above the feet: on into where the wall was, and
## up fast enough to clear it under `gravity`.
static func mantle(normal: Vector3, rise: float, gravity: float) -> Vector3:
	var into := Vector3(-normal.x, 0.0, -normal.z)
	var up := sqrt(2.0 * gravity * maxf(rise + MANTLE_CLEAR, 0.1))
	return (into.normalized() * MANTLE_IN if into.length() > 0.01 else Vector3.ZERO) + Vector3.UP * up


## Body pitch (rad) lying on a surface with this normal: 0 on a floor, π/2
## on a wall, at most MAX_PITCH under an overhang.
static func pitch_of(normal: Vector3) -> float:
	return minf(acos(clampf(normal.y, -1.0, 1.0)), MAX_PITCH)


## A surface seen by a ray from the body's centre `centre`, hitting at
## `point` with `normal`; `radius`: the body capsule's.
static func ray_surface(centre: Vector3, point: Vector3, normal: Vector3, radius: float) -> Dictionary:
	return {"gap": centre.distance_to(point) - radius, "normal": normal.normalized(), "at_y": centre.y, "top": INF}


## A plain tree's trunk as a surface: a vertical cylinder of radius
## TRUNK_RADIUS × `scale` from `base` up `height` m; empty when `centre` is
## not beside it.
static func trunk_surface(centre: Vector3, base: Vector3, scale: float, height: float, radius: float) -> Dictionary:
	var top := base.y + height
	if centre.y < base.y - 1.0 or centre.y > top + 1.0:
		return {}
	var out := Vector3(centre.x - base.x, 0.0, centre.z - base.z)
	var d := out.length()
	if d < 0.01:
		return {}
	return {"gap": d - TRUNK_RADIUS * scale - radius, "normal": out / d, "at_y": centre.y, "top": top}


## The nearer of two surfaces (either may be empty).
static func nearer(a: Dictionary, b: Dictionary) -> Dictionary:
	if a.is_empty():
		return b
	if b.is_empty():
		return a
	return a if float(a["gap"]) <= float(b["gap"]) else b

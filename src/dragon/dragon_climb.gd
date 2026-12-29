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
## Over a ledge it hauls itself up (owner play-test 2026-12-28: the old
## ballistic hop flipped it onto the ledge too fast): straight up at
## HAUL_UP times its climb speed, pressing into the wall at HAUL_PRESS
## (m/s), until its feet are MANTLE_CLEAR (m) over the ledge; then on into
## where the wall was at MANTLE_IN (m/s) for at most HAUL_FORWARD (s) until
## it stands on the floor.
const MANTLE_IN := 2.0
const MANTLE_CLEAR := 0.3
const HAUL_UP := 0.8
const HAUL_PRESS := 0.5
const HAUL_FORWARD := 0.8
## A plain trunk: climbs no higher than this under the top of its wood (m).
const PERCH := 0.5
## Plain trees' trunk radius, times their scale (as FloraFinder).
const TRUNK_RADIUS := 0.4
## The body pitches up to this (rad): π lies flat under a roof, upside down
## (docs/design/gecko_climb.md).
const MAX_PITCH := PI
## Surfaces seen within this (m) of the nearest one blend into the held
## normal, weighted toward the nearest, so the frame follows a curve and
## turns round an inside corner (gecko_climb.md).
## The weight fades to nothing at BLEND, so the held normal changes smoothly
## as the body moves and never jumps as a surface comes in or out of reach
## (owner play-test 2026-12-28: it shook at a roof's edge).
const BLEND := 1.0
## The held normal turns toward a new surface at most this fast (rad/s):
## round an edge or into a corner in about a fifth of a second.
const EDGE_TURN := 8.0
## The surface found is eased toward at this rate (1/s) before the held
## normal turns to it, so a flick between an edge's faces averages out.
const EDGE_EASE := 12.0
## Moving into a roof at least this fast (m/s) with forward held grabs it.
const ROOF_GRAB_SPEED := 1.0
## Below this speed (m/s) a climber is hanging still.
const HANG_SPEED := 0.3


## Whether the surface is worth looking for this tick: while climbing, and
## walking or flying with forward held.
static func wants_probe(mode: int, move: Vector2) -> bool:
	if mode == DragonMode.CLING:
		return true
	return (mode == DragonMode.GROUND or mode == DragonMode.AIR) and move.y > FORWARD


## Whether a dragon facing `facing` (flat) with `move` held grabs `surface`.
## A roof (or a steep overhang) is grabbed when the body moves into it at
## ROOF_GRAB_SPEED (`velocity`: flying or jumping up into it).
static func grabs(surface: Dictionary, facing: Vector3, move: Vector2, velocity := Vector3.ZERO) -> bool:
	if surface.is_empty() or move.y <= FORWARD or float(surface["gap"]) > GRAB:
		return false
	var n: Vector3 = surface["normal"]
	if n.y >= WALL_Y:
		return false
	var into := Vector3(-n.x, 0.0, -n.z)
	if into.length() < 0.2 or n.y < -0.5:
		# A roof: pressed up against it, or moving up into it.
		return bool(surface.get("pressed", false)) or velocity.dot(-n) >= ROOF_GRAB_SPEED
	var f := Vector3(facing.x, 0.0, facing.z)
	return f.length() > 0.01 and f.normalized().dot(into.normalized()) >= FACE


## A ledge no higher than this share of the leg length is a step: walking
## or flying into it, the dragon steps (hops) up it instead of grabbing its
## face (owner play-test 2026-12-29: on rough hillsides it grabbed each
## bump and turned to face into it, "spinning round" every few steps).
const STEP := 0.75
## A step-up clears the ledge by this much (m).
const STEP_CLEAR := 0.3


## How high (m) a ledge stands out of the slope the dragon stands on: its
## `rise` over the feet, less what the ground under the feet (normal
## `floor_normal`; zero when not standing) climbs over the `along`
## (horizontal) distance to it. Running up a hill, the hill is no step.
static func step_height(rise: float, along: Vector3, floor_normal: Vector3) -> float:
	var flat := Vector3(along.x, 0.0, along.z)
	if floor_normal.y < FLOOR_Y or flat.length() < 0.01:
		return rise
	var climb := -(floor_normal.x * flat.x + floor_normal.z * flat.z) / floor_normal.y
	return rise - maxf(climb, 0.0)


## Whether `surface` ahead is only a step for legs `leg_length` m long: a
## ledge (`step`: how high it stands out of the slope, m) low enough to
## step up (`step_rise`: its rise over the feet).
static func is_step(surface: Dictionary, leg_length: float) -> bool:
	return surface.has("step") and float(surface["step"]) <= STEP * leg_length


## The upward speed (m/s) that lifts the feet `rise` m (plus STEP_CLEAR)
## against `gravity`.
static func step_speed(rise: float, gravity: float) -> float:
	return sqrt(2.0 * gravity * (maxf(rise, 0.0) + STEP_CLEAR))


## Whether a contact from the body's move is a roof over it: its normal
## points down and it touches the body above its centre (`above`: the
## contact point's height over the capsule's centre, m). Owner play-test
## 2026-12-29 (movelog): sprinting up a 42° slope the physics now and then
## reported the slope's own face turned over (normal y -0.76), at the feet,
## as a ceiling for one tick; the dragon grabbed that "roof", faced into it
## (180° round) and let go.
static func is_roof(contact: Vector3, above: float) -> bool:
	return contact.y < -0.3 and above > 0.0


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
	if f.length() > 0.01:
		return f.normalized()
	if u.length() > 0.01:
		return u.normalized()
	# A roof with the facing straight along its normal: any way along it
	# (never zero, or the crawl and the body's pose would have no heading).
	return normal.cross(Vector3.RIGHT if absf(normal.x) < 0.9 else Vector3.FORWARD).normalized()


## The way the look steers over a surface with `normal` (gecko_climb.md,
## "Look steers"): the look laid on the surface, its part into the surface
## folded onto "up" (`up_along` of `heading`), so looking at a wall from
## behind means up it, looking down it means down, and along a roof means
## that way along it. Never zero.
static func forward_on(normal: Vector3, look: Vector3, heading: Vector3) -> Vector3:
	var up := up_along(normal, heading)
	var d := look.dot(normal)
	var t := look - normal * d
	if d < 0.0:
		t += up * -d
	return t.normalized() if t.length() > 0.05 else up


## The held normal `old` turned toward `target` by at most `max_turn` (rad);
## `target` itself when nothing is held yet.
static func turn_normal(old: Vector3, target: Vector3, max_turn: float) -> Vector3:
	if old == Vector3.ZERO:
		return target
	var angle := old.angle_to(target)
	if angle <= max_turn:
		return target
	var axis := old.cross(target)
	if axis.length() < 0.0001:
		axis = old.cross(Vector3.RIGHT if absf(old.x) < 0.9 else Vector3.FORWARD)
	return old.rotated(axis.normalized(), max_turn).normalized()


## Unit vector `from` turned toward `to` by share `weight` of the angle
## between them. Like Vector3.slerp, but safe when they are nearly the same
## or opposite (Godot's slerp then turns about an axis that is not quite
## unit length and logs an error: owner play-test 2026-12-28).
static func ease_toward(from: Vector3, to: Vector3, weight: float) -> Vector3:
	if from == Vector3.ZERO or to == Vector3.ZERO:
		return to
	var angle := from.angle_to(to)
	if angle < 0.001:
		return to.normalized()
	var axis := from.cross(to)
	if axis.length() < 0.001:
		axis = from.cross(Vector3.RIGHT if absf(from.x) < 0.9 else Vector3.FORWARD)
	return from.rotated(axis.normalized(), angle * clampf(weight, 0.0, 1.0)).normalized()


## `heading` carried from a surface with normal `from` onto one with normal
## `to` by the same turn, so going over an edge it keeps going the same way
## over the body (north under a roof becomes up its side face).
static func carry_heading(from: Vector3, to: Vector3, heading: Vector3) -> Vector3:
	var axis := from.cross(to)
	if axis.length() < 0.0001:
		return heading_on(to, heading)
	var h := heading.rotated(axis.normalized(), from.signed_angle_to(to, axis.normalized()))
	return heading_on(to, h)


## `heading` laid on the surface with `normal` again (the surface turned
## under it); `up_along` if it points along the normal.
static func heading_on(normal: Vector3, heading: Vector3) -> Vector3:
	var h := heading - normal * normal.dot(heading)
	return h.normalized() if h.length() > 0.1 else up_along(normal, heading)


## `heading` turned toward `target` about `normal` by at most `max_turn`
## (rad); both on the surface.
static func turn_heading(normal: Vector3, heading: Vector3, target: Vector3, max_turn: float) -> Vector3:
	var angle := heading.signed_angle_to(target, normal)
	return heading.rotated(normal, clampf(angle, -max_turn, max_turn)).normalized()


## The climber's velocity: move.y along the way it steers, move.x across it,
## at `speed` (m/s), plus the pull to the held gap; never up past a trunk's
## perch. `look`: the player's look direction (world), which steers
## (`forward_on`); zero: up the surface (`up_along` of `facing`).
static func velocity(surface: Dictionary, facing: Vector3, move: Vector2, speed: float, look := Vector3.ZERO) -> Vector3:
	var n: Vector3 = surface["normal"]
	var u := up_along(n, facing) if look == Vector3.ZERO else forward_on(n, look, facing)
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


## Letting go with flap: off the surface and up; down off a roof.
static func push_off(normal: Vector3) -> Vector3:
	var out := Vector3(normal.x, 0.0, normal.z)
	if normal.y < -0.5 or out.length() < 0.2:
		return normal * PUSH_OFF
	return out.normalized() * PUSH_OFF + Vector3.UP * PUSH_UP


## Letting go with descend: a little off the surface.
static func drop(normal: Vector3) -> Vector3:
	var out := Vector3(normal.x, 0.0, normal.z)
	return out.normalized() * DROP_OFF if out.length() > 0.01 else Vector3.ZERO


## Into the wall with `normal`, flat (unit; zero for a roof).
static func into_wall(normal: Vector3) -> Vector3:
	var into := Vector3(-normal.x, 0.0, -normal.z)
	return into.normalized() if into.length() > 0.01 else Vector3.ZERO


## Hauling over a ledge, still `left` m to rise before the feet clear it:
## its velocity (`into`: into the wall, flat; `climb_speed` m/s; `fall`: the
## downward speed it has gathered once it is over). Rising: straight up,
## pressed to the wall; over: on onto the ledge, settling under gravity.
static func haul(into: Vector3, left: float, climb_speed: float, fall: float) -> Vector3:
	if left > 0.0:
		return Vector3.UP * climb_speed * HAUL_UP + into * HAUL_PRESS
	return into * MANTLE_IN + Vector3.DOWN * fall


## How long a haul up `rise` m may take at most (s).
static func haul_time(rise: float, climb_speed: float) -> float:
	return (maxf(rise, 0.0) + MANTLE_CLEAR) / maxf(climb_speed * HAUL_UP, 0.1) + HAUL_FORWARD


## Body pitch (rad) lying on a surface with this normal: 0 on a floor, π/2
## on a wall, at most MAX_PITCH under an overhang.
static func pitch_of(normal: Vector3) -> float:
	return minf(acos(clampf(normal.y, -1.0, 1.0)), MAX_PITCH)


## A surface seen by a ray from the body's centre `centre`, hitting at
## `point` with `normal`; `radius`: the body capsule's.
## `radius`: how far the body reaches from `centre` toward `point` (the
## capsule's radius, or `capsule_extent` of the ray).
static func ray_surface(centre: Vector3, point: Vector3, normal: Vector3, radius: float) -> Dictionary:
	return {"gap": centre.distance_to(point) - radius, "normal": normal.normalized(), "at_y": centre.y, "top": INF}


## How far an upright capsule (`radius`, `half_height` from its centre to
## a tip) reaches from its centre along `dir` (unit), so a roof over its
## top is as near as a wall at its side.
static func capsule_extent(dir: Vector3, radius: float, half_height: float) -> float:
	var y := absf(dir.y)
	var h := maxf(half_height - radius, 0.0)
	if y < 0.9999:
		var t := radius / sqrt(1.0 - y * y)
		if t * y <= h:
			return t
	var dc := h * y
	return dc + sqrt(maxf(dc * dc - h * h + radius * radius, 0.0))


## The nearest of `surfaces`, its normal blended with the others within
## BLEND of it (weighted toward the nearest): the held frame follows a curve
## and turns round an inside corner. Empty when there are none.
static func blended(surfaces: Array[Dictionary]) -> Dictionary:
	var best := {}
	for s in surfaces:
		best = nearer(best, s)
	if best.is_empty():
		return best
	var g := float(best["gap"])
	var sum := Vector3.ZERO
	for s in surfaces:
		var extra := float(s["gap"]) - g
		if is_floor(s) and not is_floor(best):
			continue  # the ground at a wall's foot does not tip the wall
		if extra <= BLEND:
			sum += (s["normal"] as Vector3) * (1.0 - extra / BLEND)
	var out := best.duplicate()
	for s in surfaces:
		if bool(s.get("pressed", false)):
			out["pressed"] = true
	if sum.length() > 0.01:
		out["normal"] = sum.normalized()
	return out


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

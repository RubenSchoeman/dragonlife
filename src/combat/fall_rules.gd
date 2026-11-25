class_name FallRules
extends RefCounted
## How something let go of falls (a carried item, an animal or human let
## out of the jaws): a plain arc under gravity from where it was let go,
## with the carrier's velocity, down to whatever is below it. No bounce,
## no tumbling, no air drag but a top falling speed. The whole fall is
## worked out once when it is let go (`landing`), so the server sends one
## update and every machine draws the same arc (`at`). Plain static rules.
## See docs/design/fauna.md, "Dropping".

## Pull down (m/s², the dragons' own: DragonDef.gravity).
const GRAVITY := 22.0
## Falling no faster than this (m/s).
const MAX_FALL_SPEED := 60.0
## Step (s) the fall is traced in to find where it lands.
const STEP := 1.0 / 30.0
## A fall stops after this long wherever it is (s; a guard, never reached
## over the world's terrain).
const MAX_TIME := 20.0
## Sideways speed (m/s) kept at most: a dive's speed does not fling things
## across a valley.
const MAX_THROW := 30.0


## The velocity something let go keeps: the carrier's, sideways speed capped.
static func start_velocity(carrier: Vector3) -> Vector3:
	var flat := Vector3(carrier.x, 0.0, carrier.z).limit_length(MAX_THROW)
	return Vector3(flat.x, clampf(carrier.y, -MAX_FALL_SPEED, MAX_THROW), flat.z)


## Where a fall from `from` with velocity `vel` is `t` seconds after it
## started (before it lands).
static func at(from: Vector3, vel: Vector3, t: float) -> Vector3:
	var flat := Vector3(vel.x, 0.0, vel.z) * t
	return from + flat + Vector3.UP * _drop(vel.y, t)


## The falling speed (m/s, downward is negative) after `t` seconds.
static func vertical_speed(vy: float, t: float) -> float:
	return maxf(vy - GRAVITY * t, -MAX_FALL_SPEED)


## Traces the fall. `ground` is (x, z, y) -> the height of what lies under
## the point (x, y, z): the ground, the sea floor, a tree's floor. Returns
## {"time": seconds to land, "to": where it lands, "speed": how fast it
## hits (m/s, ≥ 0), "height": metres from the top of the arc to where it
## lands}.
static func landing(from: Vector3, vel: Vector3, ground: Callable) -> Dictionary:
	var top := from.y
	var g0: float = ground.call(from.x, from.z, from.y)
	if from.y <= g0:
		return {"time": 0.0, "to": Vector3(from.x, g0, from.z), "speed": 0.0, "height": 0.0}
	var t := 0.0
	var prev := from
	while t < MAX_TIME:
		var t1 := t + STEP
		var p := at(from, vel, t1)
		top = maxf(top, p.y)
		var g: float = ground.call(p.x, p.z, prev.y)
		if p.y <= g:
			# Between the last two points: where the arc crossed the ground.
			var share := clampf((prev.y - g) / maxf(prev.y - p.y, 0.0001), 0.0, 1.0)
			var tl := t + STEP * share
			var land := at(from, vel, tl)
			land.y = g
			return {"time": tl, "to": land, "speed": -minf(vertical_speed(vel.y, tl), 0.0), "height": maxf(top - g, 0.0)}
		prev = p
		t = t1
	var end := at(from, vel, MAX_TIME)
	var ge: float = ground.call(end.x, end.z, end.y)
	end.y = maxf(end.y, ge)
	return {"time": MAX_TIME, "to": end, "speed": MAX_FALL_SPEED, "height": maxf(top - end.y, 0.0)}


## Height gained (negative: dropped) after `t` s starting at upward speed
## `vy`, falling no faster than MAX_FALL_SPEED.
static func _drop(vy: float, t: float) -> float:
	vy = maxf(vy, -MAX_FALL_SPEED)
	# Time until it reaches the top speed.
	var tc := (vy + MAX_FALL_SPEED) / GRAVITY
	if t <= tc:
		return vy * t - 0.5 * GRAVITY * t * t
	return vy * tc - 0.5 * GRAVITY * tc * tc - MAX_FALL_SPEED * (t - tc)

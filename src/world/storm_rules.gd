class_name StormRules
extends RefCounted
## When storms start on their own, and what lightning does (plain,
## unit-tested; StormService runs them on the server). See
## docs/design/storms.md.

## In-game hours between looks for a new storm.
const CHECK_HOURS := 1.0
## In-game days a storm keeps away after the last one ended.
const QUIET_DAYS := 1.0
## A strike lands where the storm is at least this strong.
const STRIKE_STRENGTH := 0.5


## Chance a storm starts at one look (every CHECK_HOURS): the kinds'
## storms a day × the world ratio, spread over the looks of a day.
static func start_chance(defs: Array, ratio: float) -> float:
	var per_day := 0.0
	for d: StormDef in defs:
		per_day += maxf(d.per_day, 0.0)
	return clampf(per_day * maxf(ratio, 0.0) * CHECK_HOURS / 24.0, 0.0, 1.0)


## Whether a storm may start at clock `now`: none on, players on, the
## last one ended over QUIET_DAYS ago.
static func may_start(state: StormState, now: float, day_length: float, players: int) -> bool:
	if players <= 0 or state.is_on(now):
		return false
	return state.last_end == -INF or now - state.last_end >= QUIET_DAYS * day_length


## A kind picked by weight (`pick` 0..1), or null.
static func pick_def(defs: Array, pick: float) -> StormDef:
	var total := 0.0
	for d: StormDef in defs:
		total += maxf(d.weight, 0.0)
	if total <= 0.0:
		return null
	var left := pick * total
	for d: StormDef in defs:
		if d.weight <= 0.0:
			continue
		left -= d.weight
		if left < 0.0:
			return d
	return defs[-1]


## Strikes due in `dt` seconds (a whole number from the rate and the random
## `r` 0..1 for the fraction).
static func strikes_due(def: StormDef, dt: float, r: float) -> int:
	var n := def.strikes_per_minute / 60.0 * dt
	return floori(n) + (1 if r < n - floorf(n) else 0)


## Whether a body is struck by a bolt at `at`: on the ground (not flying)
## and within the hit radius plus its own radius, horizontally, and not far
## above or below the point.
static func is_struck(def: StormDef, at: Vector3, body: Vector3, body_radius: float, flying: bool) -> bool:
	if flying:
		return false
	if absf(body.y - at.y) > def.hit_radius + body_radius + 4.0:
		return false
	return Vector2(body.x - at.x, body.z - at.z).length() <= def.hit_radius + body_radius


## A random point (x, z) in the storm where it is at least STRIKE_STRENGTH
## strong at clock `t`, or Vector2.INF after a few tries.
static func random_point(state: StormState, t: float, rng: RandomNumberGenerator) -> Vector2:
	for i in 12:
		var local := Vector3(rng.randf_range(-0.5, 0.5) * state.length, 0.0, rng.randf_range(-0.5, 0.5) * state.width)
		var w := state.to_world(local, t)
		var p := Vector2(w.x, w.z)
		if state.strength_at(p, t) >= STRIKE_STRENGTH:
			return p
	return Vector2.INF


## A point (x, z) up to the def's aim miss from `target`.
static func aim_near(def: StormDef, target: Vector2, rng: RandomNumberGenerator) -> Vector2:
	return target + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * def.aim_miss

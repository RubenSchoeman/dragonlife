class_name ArcherAim
extends RefCounted
## Where an archer (or later a catapult) shoots: the low arc onto where the
## target will be when the shot comes down (lead), turned by an aim error
## that grows with distance (spread), and never past its range. Plain rules;
## FaunaSim calls them when a human in SHOOT lets go. Dodging falls out of
## the lead: a dragon that turns or changes speed after the shot is missed.
## See docs/design/siege.md, "Archer aim".

## Share of a missile's flat reach (speed² / gravity) a shooter uses, so
## the arcs stay sane.
const RANGE_SHARE := 0.9
## Rounds of "where will it be when the shot gets there" (fixed point).
const LEAD_PASSES := 2
## The shot leaves this high over its feet (× height × scale): the bow hand.
const RELEASE_HEIGHT := 0.82
## ...and this far (m) in front of it.
const RELEASE_AHEAD := 0.4


## How far (m) `h` shoots `ab`: 90 % of the flat reach, capped by its
## `missile_range` (no cap without a shooter).
static func reach(ab: AbilityDef, h: HumanDef = null) -> float:
	var flat := ab.speed * ab.speed / ab.gravity if ab.gravity > 0.0 else INF
	return minf(flat * RANGE_SHARE, h.missile_range if h != null else INF)


## Whether `to` is within its range from `from` (straight-line distance).
static func in_range(ab: AbilityDef, h: HumanDef, from: Vector3, to: Vector3) -> bool:
	return from.distance_to(to) <= reach(ab, h)


## Seconds the low arc from `from` takes to come down on `to`.
static func flight_time(ab: AbilityDef, from: Vector3, to: Vector3) -> float:
	var pitch := AbilityRules.lob_pitch(ab, to - from)
	var flat := Vector2(to.x - from.x, to.z - from.z).length()
	return flat / maxf(ab.speed * cos(pitch), 0.01)


## Where to aim for a target at `target` moving at `velocity`: where it will
## be when the shot arrives.
static func lead(ab: AbilityDef, from: Vector3, target: Vector3, velocity: Vector3) -> Vector3:
	var p := target
	for i in LEAD_PASSES:
		p = target + velocity * flight_time(ab, from, p)
	return p


## σ (rad) of the aim error at `dist` m.
static func spread(h: HumanDef, dist: float) -> float:
	return h.aim_spread + h.aim_spread_per_m * dist


## The launch velocity of one shot of `ab` by `h` from `from` at a target at
## `target` moving at `velocity`; the aim error is drawn from `rng` (none
## without one).
static func aim(ab: AbilityDef, h: HumanDef, from: Vector3, target: Vector3, velocity: Vector3,
		rng: RandomNumberGenerator = null) -> Vector3:
	var v := AbilityRules.lob_velocity(ab, from, lead(ab, from, target, velocity))
	var sigma := spread(h, from.distance_to(target)) if h != null else 0.0
	if rng == null or sigma <= 0.0:
		return v
	return scatter(v, rng.randfn(0.0, sigma), rng.randfn(0.0, sigma))


## `v` turned `yaw_err` (rad) to the side and `pitch_err` up.
static func scatter(v: Vector3, yaw_err: float, pitch_err: float) -> Vector3:
	var out := v.rotated(Vector3.UP, yaw_err)
	var side := out.cross(Vector3.UP)
	if side.length_squared() < 1e-6:
		return out
	return out.rotated(side.normalized(), pitch_err)


## Where a human's shot leaves: its bow hand.
static func release_point(c: Creature) -> Vector3:
	return c.position + Vector3.UP * c.def.height * RELEASE_HEIGHT * c.scale + c.forward() * RELEASE_AHEAD

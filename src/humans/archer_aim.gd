class_name ArcherAim
extends RefCounted
## Where an archer or a catapult shoots: the low arc onto where the
## target will be when the shot comes down (lead), turned by an aim error
## that grows with distance and with how fast the target crosses its view
## (spread), and never past its range. Plain rules;
## FaunaSim calls them when a shooter (HumanDef or SiegeDef) in SHOOT lets
## go. Dodging falls out of the lead: a dragon that turns or changes speed
## after the shot is missed.
## See docs/design/siege.md, "Archer aim".

## Share of a missile's flat reach (speed² / gravity) a shooter uses, so
## the arcs stay sane.
const RANGE_SHARE := 0.9
## Rounds of "where will it be when the shot gets there" (fixed point).
const LEAD_PASSES := 4
## The shot leaves this high over its feet (× height × scale): the bow hand.
const RELEASE_HEIGHT := 0.82
## ...and this far (m) in front of it.
const RELEASE_AHEAD := 0.4


## How far (m) `def` shoots `ab`: 90 % of the flat reach, capped by its
## `missile_range` (a human) or `max_range` (siege); no cap without a shooter.
static func reach(ab: AbilityDef, def: FaunaDef = null) -> float:
	var flat := ab.speed * ab.speed / ab.gravity if ab.gravity > 0.0 else INF
	var cap := INF
	if def is HumanDef:
		cap = (def as HumanDef).missile_range
	elif def is SiegeDef:
		cap = (def as SiegeDef).max_range
	return minf(flat * RANGE_SHARE, cap)


## Whether `to` is within its range from `from` (straight-line distance; a
## siege engine also not nearer than its `min_range`, flat).
static func in_range(ab: AbilityDef, def: FaunaDef, from: Vector3, to: Vector3) -> bool:
	if def is SiegeDef and Vector2(to.x - from.x, to.z - from.z).length() < (def as SiegeDef).min_range:
		return false
	return from.distance_to(to) <= reach(ab, def)


## Seconds the low arc from `from` takes to come down on `to`.
static func flight_time(ab: AbilityDef, from: Vector3, to: Vector3) -> float:
	var pitch := AbilityRules.lob_pitch(ab, to - from)
	var flat := Vector2(to.x - from.x, to.z - from.z).length()
	return flat / maxf(ab.speed * cos(pitch), 0.01)


## Where to aim for a target at `target` moving at `velocity`: where it will
## be when the shot arrives (`share` of the way there: a catapult crew's
## half lead).
static func lead(ab: AbilityDef, from: Vector3, target: Vector3, velocity: Vector3, share: float = 1.0) -> Vector3:
	var p := target
	for i in LEAD_PASSES:
		p = target + velocity * share * flight_time(ab, from, p)
	return p


## σ (rad) of the aim error of `def` at `dist` m, at a target crossing its
## view at `crossing` m/s (0 for a non-shooter).
static func spread(def: FaunaDef, dist: float, crossing: float = 0.0) -> float:
	if def is HumanDef:
		var h := def as HumanDef
		return h.aim_spread + h.aim_spread_per_m * dist + h.aim_spread_per_speed * crossing
	if def is SiegeDef:
		var g := def as SiegeDef
		return g.aim_spread + g.aim_spread_per_m * dist + g.aim_spread_per_speed * crossing
	return 0.0


## The part of `velocity` (m/s) across the line from `from` to `target`.
static func crossing_speed(from: Vector3, target: Vector3, velocity: Vector3) -> float:
	var los := target - from
	if los.length_squared() < 1e-6:
		return velocity.length()
	los = los.normalized()
	return (velocity - los * velocity.dot(los)).length()


## The launch velocity of one shot of `ab` by `def` from `from` at a target
## at `target` moving at `velocity`; the aim error is drawn from `rng` (none
## without one).
static func aim(ab: AbilityDef, def: FaunaDef, from: Vector3, target: Vector3, velocity: Vector3,
		rng: RandomNumberGenerator = null) -> Vector3:
	var share := (def as SiegeDef).lead_share if def is SiegeDef else 1.0
	var v := AbilityRules.lob_velocity(ab, from, lead(ab, from, target, velocity, share))
	var sigma := spread(def, from.distance_to(target), crossing_speed(from, target, velocity)) if def != null else 0.0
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


## Where a shot leaves: a human's bow hand, a catapult's arm.
static func release_point(c: Creature) -> Vector3:
	if c.def is SiegeDef:
		return c.position + Vector3.UP * (c.def as SiegeDef).release_height * c.scale
	return c.position + Vector3.UP * c.def.height * RELEASE_HEIGHT * c.scale + c.forward() * RELEASE_AHEAD

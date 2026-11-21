class_name ProduceRules
extends RefCounted
## What farm animals give (milk, eggs, wool) as stock worked out from the
## clock, never ticked: a pen's record [stock, at] (units, in-game hours)
## plus heads × the hours since `at` / `FaunaDef.produce_hours`, up to heads
## × `produce_max`. A pen with no record is full. Plain static rules. See
## docs/design/farms.md, "Phase 25".


## In-game hours since the world began.
static func hours_of(clock: WorldClock) -> float:
	return clock.seconds / maxf(clock.day_length, 0.001) * 24.0


## Whether animals of `def` give anything.
static func gives(def: FaunaDef) -> bool:
	return def != null and def.produce != &"" and def.produce_hours > 0.0


## Most units `heads` of `def` hold.
static func cap(def: FaunaDef, heads: int) -> float:
	return float(maxi(heads, 0)) * def.produce_max if gives(def) else 0.0


## Units in stock at hour `now` for record `rec` ([stock, at]; empty: full).
static func stock_at(rec: Array, heads: int, def: FaunaDef, now: float) -> float:
	if not gives(def):
		return 0.0
	var top := cap(def, heads)
	if rec.size() < 2:
		return top
	var grown := float(rec[0]) + float(heads) * maxf(now - float(rec[1]), 0.0) / def.produce_hours
	return clampf(grown, 0.0, top)


## Takes up to `n` whole units at hour `now`; returns the record after and
## how many were taken: [[stock, now], taken].
static func take(rec: Array, n: int, heads: int, def: FaunaDef, now: float) -> Array:
	var have := stock_at(rec, heads, def, now)
	var taken := mini(maxi(n, 0), floori(have + 0.0001))
	return [[have - taken, now], taken]

class_name CarryRules
extends RefCounted
## Loads of goods a farm's farmers carry along the road to their castle's
## store: one leaves at each of LOAD_HOURS when the farm's store holds at
## least MIN_UNITS, up to LOAD_KG (by GoodDef.weight), the goods with most
## units first. Live, a farmer walks it there (FarmerBrain job CART);
## off-screen FarmWork.advance ships it at the hour. Plain static rules.
## See docs/design/farms.md, "Phase 28".

## Hours of the day (o'clock) a load leaves.
const LOAD_HOURS: Array[float] = [10.0, 15.0]
## A store with fewer units sends no load.
const MIN_UNITS := 10.0
## Most a load weighs (kg).
const LOAD_KG := 60.0
## A live farmer still takes a load this many hours after its hour (spawned
## late, or busy fleeing); later it is skipped.
const SLACK := 3.0
## Off-screen, loads are worked out at most this many hours back.
const MAX_BACK := 240.0


## The load hours (in-game hours since the world began) after `after` up to
## and including `upto`, oldest first; none further back than MAX_BACK.
static func hours_between(after: float, upto: float) -> Array[float]:
	var out: Array[float] = []
	var from := maxf(after, upto - MAX_BACK)
	if upto <= from:
		return out
	var day := floorf(from / 24.0)
	while day * 24.0 <= upto:
		for h in LOAD_HOURS:
			var t := day * 24.0 + h
			if t > from and t <= upto:
				out.append(t)
		day += 1.0
	return out


## The load hour a live farmer should carry now (the latest after
## `carried`, at most SLACK hours ago), or -INF for none.
static func due(carried: float, now: float) -> float:
	var hours := hours_between(maxf(carried, now - SLACK), now)
	return hours[hours.size() - 1] if not hours.is_empty() else -INF


## Whether `store` holds enough for a load.
static func enough(store: FarmStore) -> bool:
	return store.total() >= MIN_UNITS - FarmStore.DUST


## Takes a load out of `store`: [[good, units], ...] (whole units), the
## goods with most units first (ties by id), each as many units as fit in
## what is left of LOAD_KG. Empty when the store holds too little.
static func load(store: FarmStore) -> Array:
	var out: Array = []
	if not enough(store):
		return out
	var order: Array = store.goods.keys()
	order.sort_custom(func(a: StringName, b: StringName) -> bool:
		var ua := store.units(a)
		var ub := store.units(b)
		return ua > ub if not is_equal_approx(ua, ub) else String(a) < String(b))
	var left := LOAD_KG
	for g: StringName in order:
		var def := GoodDef.by_id(g)
		var kg := def.weight if def != null else 10.0
		var n := floorf(minf(store.units(g), left / kg))
		if n < 1.0:
			continue
		store.take(g, n)
		out.append([g, int(n)])
		left -= n * kg
	return out


## Units in a load.
static func units_of(load_list: Array) -> int:
	var n := 0
	for e: Array in load_list:
		n += int(e[1])
	return n


## Kilograms in a load.
static func kg_of(load_list: Array) -> float:
	var kg := 0.0
	for e: Array in load_list:
		var def := GoodDef.by_id(e[0])
		kg += float(e[1]) * (def.weight if def != null else 10.0)
	return kg

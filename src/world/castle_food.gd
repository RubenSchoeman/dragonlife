class_name CastleFood
extends RefCounted
## How well one castle's people are fed (Phase 29): its soldiers eat from
## the castle's store (HumanDef.eats food value a day each), the goods with
## most units first. `fed` (0..1) eases toward the share of the need eaten,
## and a hungry castle regrows and gets recruits slower (`regrow_ratio`, a
## multiplier on the days: architecture rule 5). Plain class (the static
## rules) holding one castle's state. See docs/design/economy.md, "Phase 29".

## `fed` moves all the way to the share eaten over this many in-game days.
const EASE_DAYS := 1.0
## A starving castle (fed 0) regrows and levies at this share of the pace.
const HUNGRY_RATIO := 0.25
## A castle wants this many days of its full garrison's need (prices).
const WANT_DAYS := 3.0
## Food a castle without farms starts with (good id -> weight).
const PLAIN_STOCK := {&"wheat": 1.0, &"barley": 1.0}
## Less food than this is none (float dust).
const DUST := 0.001

## 0 (starving) .. 1 (well fed). Saved as "fed" when under 1.
var fed := 1.0
## Clock hour (ProduceRules.hours_of) of its last meal; -INF until first
## looked at. Saved as "ate_at".
var ate_at := -INF
## Bumped when `fed` changes (the castle record is sent again; Phase 29).
var version := 0


## Food value a day for `counts` (role -> humans; horses and catapults eat
## nothing from the store, nor do roles without a HumanDef).
static func need_of(counts: Dictionary) -> float:
	var n := 0.0
	for role: Variant in counts:
		var h := HumanDef.by_id(StringName(str(role)))
		if h != null:
			n += maxf(h.eats, 0.0) * maxi(int(counts[role]), 0)
	return n


## Food value a day for the humans left in `g`.
static func need_per_day(g: CastleGarrison) -> float:
	return need_of(g.left) if not g.cleared else 0.0


## Food value a day for `g` at full strength (what it wants in store).
static func full_need(g: CastleGarrison) -> float:
	return need_of(g.full)


## Takes `need × days` food value out of `store`, the edible good with most
## units first (ties by id), a unit at a time down to fractions. Returns
## the share eaten (0..1; 1 when nothing was needed).
static func eat(store: FarmStore, days: float, need: float) -> float:
	var wanted := maxf(need, 0.0) * maxf(days, 0.0)
	if wanted <= DUST:
		return 1.0
	var left := wanted
	while left > DUST:
		var g := most_held(store)
		if g == &"":
			break
		var value := GoodDef.by_id(g).value()
		var units := minf(1.0, left / value)
		var took := store.take(g, units)
		if took <= 0.0:
			break
		left -= took * value
	return clampf(1.0 - left / wanted, 0.0, 1.0)


## The edible good `store` holds most units of (&"" when none).
static func most_held(store: FarmStore) -> StringName:
	var best := &""
	var best_n := 0.0
	for g in store.edible():
		var n := store.units(g)
		if best == &"" or n > best_n + FarmStore.DUST or (absf(n - best_n) <= FarmStore.DUST and String(g) < String(best)):
			best = g
			best_n = n
	return best


## `days` passed in which the share `share` of the need was eaten.
func ease(share: float, days: float) -> void:
	set_fed(lerpf(fed, clampf(share, 0.0, 1.0), clampf(days / EASE_DAYS, 0.0, 1.0)))


## Sets `fed` (0..1; above 0.9999 is 1).
func set_fed(f: float) -> void:
	f = clampf(f, 0.0, 1.0)
	if f > 0.9999:
		f = 1.0
	if f != fed:
		fed = f
		version += 1


## Regrowth and levy days × this: a quarter pace starving, full when fed.
func regrow_ratio() -> float:
	return lerpf(HUNGRY_RATIO, 1.0, clampf(fed, 0.0, 1.0))


## A castle's start stock: `days` of `need` in goods by `weights` (good id
## -> weight; food goods only), as {good: units}.
static func start_stock(need: float, days: float, weights: Dictionary) -> Dictionary:
	var out := {}
	var total := 0.0
	for g: Variant in weights:
		var def := GoodDef.by_id(StringName(str(g)))
		if def != null and def.value() > 0.0 and float(weights[g]) > 0.0:
			total += float(weights[g])
	if total <= 0.0 or need <= 0.0 or days <= 0.0:
		return out
	for g: Variant in weights:
		var def := GoodDef.by_id(StringName(str(g)))
		if def == null or def.value() <= 0.0 or float(weights[g]) <= 0.0:
			continue
		var food := need * days * float(weights[g]) / total
		out[def.id] = snappedf(food / def.value(), 0.01)
	return out


## Good id -> weight from the crops of farm styles `defs` (each crop's
## `yield_good` by its crop weight); PLAIN_STOCK when they grow nothing.
static func stock_weights(defs: Array) -> Dictionary:
	var out := {}
	for def: FarmDef in defs:
		if def == null:
			continue
		for crop: Variant in def.crop_weights:
			var c := CropDef.by_id(StringName(str(crop)))
			if c != null and c.yield_good != &"":
				out[c.yield_good] = float(out.get(c.yield_good, 0.0)) + maxf(float(def.crop_weights[crop]), 0.0)
	return out if not out.is_empty() else PLAIN_STOCK.duplicate()


## The record's keys ("fed" when under 1, "ate_at" once set).
func to_save(record: Dictionary) -> void:
	if fed < 1.0:
		record["fed"] = snappedf(fed, 0.0001)
	if ate_at != -INF:
		record["ate_at"] = snappedf(ate_at, 0.0001)


func from_save(record: Dictionary) -> void:
	var f: Variant = record.get("fed", 1.0)
	set_fed(float(f) if (f is float or f is int) else 1.0)
	var a: Variant = record.get("ate_at", null)
	ate_at = float(a) if (a is float or a is int) else -INF


## "fed 0.80, regrowth × 0.85".
func describe() -> String:
	return "fed %.2f, regrowth × %.2f" % [fed, regrow_ratio()]

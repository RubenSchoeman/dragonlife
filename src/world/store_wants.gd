class_name StoreWants
extends RefCounted
## What a store wants of each good (units), which PriceRules turns into
## prices. A farm sells what it makes (wants none of it: the more it holds,
## the cheaper) and wants a little of other food; a castle wants food as
## one need (food value: every edible good shares one price factor) and a
## little wool. Plain static. See docs/design/economy.md, "Phase 29".

## A farm wants this many units of each edible good it does not make (its
## farmers eat).
const FARM_WANT := 4.0
## A castle wants this many units of each non-food good it buys (wool:
## cloth for its soldiers).
const CASTLE_WANT := 10.0
## Castle goods that are not food but that it buys.
const CASTLE_GOODS: Array[StringName] = [&"wool"]
## A castle's food want (food value) until its soldiers eat (Phase 29
## task 2 works it out from its garrison).
const FOOD_WANT := 300.0


## The goods farm style `def` makes: its pens' produce and its crops'
## yields (sorted ids).
static func made_by(def: FarmDef) -> Array[StringName]:
	var out: Array[StringName] = []
	if def == null:
		return out
	for kind: Variant in def.pens:
		var f := FaunaDef.find(StringName(str(kind)))
		if f != null and f.produce != &"" and not out.has(f.produce):
			out.append(f.produce)
	for crop: Variant in def.crop_weights:
		var c := CropDef.by_id(StringName(str(crop)))
		if c != null and c.yield_good != &"" and not out.has(c.yield_good):
			out.append(c.yield_good)
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


## Good id -> units wanted by a farm of style `def`: 0 for what it makes,
## FARM_WANT for other edible goods, 0 for the rest.
static func of_farm(def: FarmDef) -> Dictionary:
	var made := made_by(def)
	var out := {}
	for id: String in ContentRegistry.ids("goods"):
		var g := GoodDef.by_id(StringName(id))
		if g == null:
			continue
		out[g.id] = FARM_WANT if g.is_food() and not made.has(g.id) else 0.0
	return out


## Good id -> units wanted by a castle, for its non-food goods (food is one
## need: see `price_list`'s `food_want`).
static func of_castle() -> Dictionary:
	var out := {}
	for id: String in ContentRegistry.ids("goods"):
		var g := GoodDef.by_id(StringName(id))
		if g != null and not g.is_food():
			out[g.id] = CASTLE_WANT if CASTLE_GOODS.has(g.id) else 0.0
	return out


## Every good known to content at `store`: good id -> {"buy": coin asked a
## unit, "sell": coin paid a unit (0: it does not buy it), "price": the
## middle, "held": units, "want": units (or the food want, for food under
## one need)}. `food_want` ≥ 0 makes every edible good share one factor
## from the store's food value against it (a castle); < 0 prices each by
## `wants` (a farm).
static func price_list(store: FarmStore, wants: Dictionary, food_want: float = -1.0) -> Dictionary:
	var out := {}
	var food_held := store.food_value()
	for id: String in ContentRegistry.ids("goods"):
		var g := GoodDef.by_id(StringName(id))
		if g == null:
			continue
		var held := store.units(g.id)
		var middle: float
		var want: float
		if food_want >= 0.0 and g.is_food():
			want = food_want
			middle = g.base_price * PriceRules.factor(food_held, food_want)
		else:
			want = float(wants.get(g.id, 0.0))
			middle = PriceRules.price(g.base_price, held, want)
		out[g.id] = {"buy": PriceRules.buy_price(middle), "sell": PriceRules.sell_price(middle, want > 0.0),
				"price": middle, "held": held, "want": want}
	return out


## The price list as console lines ("  wheat  buy 4  sell 2  (held 3, wants 4)").
static func describe(list: Dictionary) -> PackedStringArray:
	var keys := list.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return String(a) < String(b))
	var lines := PackedStringArray()
	for g: StringName in keys:
		var e: Dictionary = list[g]
		lines.append("  %-13s buy %3d  sell %s  (holds %s, wants %s)" % [g, int(e["buy"]), "%3d" % int(e["sell"]) if int(e["sell"]) > 0 else "  -",
				FarmStore._n(float(e["held"])), FarmStore._n(float(e["want"]))])
	return lines

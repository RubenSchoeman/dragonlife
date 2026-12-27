class_name FarmStore
extends RefCounted
## What one farm's barn holds: good id -> units (a float: a dragon eats a
## unit a bite at a time), up to `capacity` units in all. Farmers add to it
## (a full store turns the rest away); a dragon in the broken barn eats the
## most filling edible good first. Plain class. See docs/design/farms.md,
## "Phase 27".

## Below this a good is gone (float dust from bites).
const DUST := 0.001

## Good id -> units.
var goods := {}
## Most units it holds, all goods together.
var capacity := 0
## Whole coins in its purse (Phase 29: coin is a purse, not a good; it
## takes no room and a dragon cannot eat it).
var coin := 0
## The purse at the start (the style's `start_coin`): saved only when
## `coin` differs from it.
var start_coin := 0
## Its goods changed since it was made (add, take, a saved record): a
## castle's store is saved only then (Phase 29: else it is its start stock).
var touched := false
## Bumped on every change to its goods or purse (the castle record is sent
## to clients again only then; Phase 29).
var version := 0


func _init(p_capacity: int = 0, p_start_coin: int = 0) -> void:
	capacity = p_capacity
	start_coin = maxi(p_start_coin, 0)
	coin = start_coin


## Pays `n` coins out of the purse: false (and nothing paid) when it holds
## less.
func pay(n: int) -> bool:
	if n < 0 or n > coin:
		return false
	coin -= n
	if n > 0:
		version += 1
	return true


## Takes `n` coins into the purse.
func receive(n: int) -> void:
	coin += maxi(n, 0)
	if n > 0:
		version += 1


## Sets the purse (console, tests).
func set_coin(n: int) -> void:
	if maxi(n, 0) != coin:
		coin = maxi(n, 0)
		version += 1


## Whether the purse differs from its start (then it is saved).
func coin_differs() -> bool:
	return coin != start_coin


## A saved purse (the record's "coin"; missing: the start).
func coin_from_save(v: Variant) -> void:
	if v is float or v is int:
		set_coin(int(v))


func units(good: StringName) -> float:
	return float(goods.get(good, 0.0))


func total() -> float:
	var n := 0.0
	for g: StringName in goods:
		n += float(goods[g])
	return n


## Units it still has room for.
func space() -> float:
	return maxf(float(capacity) - total(), 0.0)


func is_empty() -> bool:
	return goods.is_empty()


## Puts up to `n` units of `good` in; returns how many went in (the rest,
## with no room, is lost).
func add(good: StringName, n: float) -> float:
	var took := minf(maxf(n, 0.0), space())
	if good == &"" or took <= 0.0:
		return 0.0
	goods[good] = units(good) + took
	touched = true
	version += 1
	return took


## Takes up to `n` units of `good` out; returns how many came out.
func take(good: StringName, n: float) -> float:
	var took := minf(maxf(n, 0.0), units(good))
	if took <= 0.0:
		return 0.0
	var left := units(good) - took
	touched = true
	version += 1
	if left < DUST:
		goods.erase(good)
	else:
		goods[good] = left
	return took


## The edible goods it holds, most filling first (GoodDef.value; ties by
## id). Goods with no GoodDef are left out.
func edible() -> Array[StringName]:
	var out: Array[StringName] = []
	for g: StringName in goods:
		var def := GoodDef.by_id(g)
		if def != null and def.is_food() and def.value() > 0.0:
			out.append(g)
	out.sort_custom(func(a: StringName, b: StringName) -> bool:
		var va := GoodDef.by_id(a).value()
		var vb := GoodDef.by_id(b).value()
		return va > vb if not is_equal_approx(va, vb) else String(a) < String(b))
	return out


## A dragon eats up to `portions` food portions off the most filling edible
## good. Returns [good, portions eaten] (portions 0 and good &"" when there
## is nothing to eat).
func bite(portions: float) -> Array:
	var list := edible()
	if list.is_empty() or portions <= 0.0:
		return [&"", 0.0]
	var g := list[0]
	var def := GoodDef.by_id(g)
	var unit_portions := maxf(def.portions, 0.001)
	var used := take(g, portions / unit_portions)
	return [g, used * unit_portions]


## Food (FoodDef.food) in all its edible goods.
func food_value() -> float:
	var n := 0.0
	for g in edible():
		n += GoodDef.by_id(g).value() * units(g)
	return n


## farms.json and the farm record: {good: units}.
func to_save() -> Dictionary:
	var out := {}
	for g: StringName in goods:
		out[String(g)] = snappedf(float(goods[g]), 0.001)
	return out


## Takes a saved record: bad and unknown goods dropped, filled no further
## than its capacity (in id order).
func from_save(data: Variant) -> void:
	goods.clear()
	version += 1
	if not data is Dictionary:
		return
	touched = true
	var keys: Array = (data as Dictionary).keys()
	# By name: StringNames sort by where they sit in memory, not by name.
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
	for key: Variant in keys:
		var v: Variant = data[key]
		var g := StringName(str(key))
		if (v is float or v is int) and float(v) > 0.0 and GoodDef.exists(g):
			add(g, float(v))


## "milk 4, eggs 2.5 (6.5/120)".
func describe() -> String:
	var keys := goods.keys()
	# By name: StringNames sort by where they sit in memory, not by name.
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
	var parts := PackedStringArray()
	for g: StringName in keys:
		parts.append("%s %s" % [g, _n(float(goods[g]))])
	return "%s (%s/%d), %d coin" % [", ".join(parts) if not parts.is_empty() else "empty", _n(total()), capacity, coin]


static func _n(x: float) -> String:
	return str(int(roundf(x))) if is_equal_approx(x, roundf(x)) else "%.1f" % x

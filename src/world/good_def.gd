class_name GoodDef
extends Resource
## One kind of farm good as data (`content/goods/*.tres`): what a farm's
## store holds (milk, eggs, wool, grain, vegetables, meat). An edible good
## names the food a dragon gets from it. Goods are the seed of the human
## economy. See docs/design/farms.md, "Phase 27", and docs/ADDING_CONTENT.md.

@export var id: StringName
@export var display_name := ""
## Colour of a unit (a pail, basket, sack or side of meat) when drawn.
@export var color := Color(0.7, 0.6, 0.4)
## Weight of one unit (kg): what a farmer carries (Phase 28).
@export var weight := 10.0
## The food (a FoodDef id) a dragon gets by eating a unit; empty: not food.
@export var food: StringName = &""
## Food portions one unit gives.
@export var portions := 1.0
## Coin a unit fetches where a store holds what it wants (PriceRules moves
## it from 0.5 to 2 times this; Phase 29).
@export var base_price := 2.0


## The good with this id, or null.
static func by_id(wanted: StringName) -> GoodDef:
	return ContentRegistry.get_def("goods", wanted) as GoodDef


static func exists(wanted: StringName) -> bool:
	return ContentRegistry.has("goods", wanted)


func is_food() -> bool:
	return food != &""


## How filling one unit is (food × portions; 0 when not food): the store is
## eaten most filling first.
func value() -> float:
	if not is_food():
		return 0.0
	var f := FoodDef.load_by_id(food)
	return f.food * portions if f != null else 0.0


## What is wrong with the numbers (empty when all is well). Whether the food
## exists is checked by the registry.
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	var what := "good %s" % id
	if weight <= 0.0:
		out.append("%s: weight must be over 0" % what)
	if base_price <= 0.0:
		out.append("%s: base_price must be over 0" % what)
	if is_food() and portions <= 0.0:
		out.append("%s: a food good needs portions over 0" % what)
	return out

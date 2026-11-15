class_name FeedRules
extends RefCounted
## Where a dragon's mouth is when it eats or drinks, and what it can reach.
## Plain rules; the Session applies them on the server.
## See docs/design/vitals.md.

## A food item this close (m) to the mouth can be eaten.
const FOOD_REACH := 2.5
## The mouth may be at most this far (m) above the water surface to drink.
const DRINK_HEIGHT := 1.5
## The server's copy of a remote dragon lags a little; reach gets this slack.
const REACH_SLACK := 1.0


## The mouth with the head lowered: in front of the chest, near the ground.
static func mouth(def: DragonDef, pos: Vector3, yaw: float) -> Vector3:
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	return pos + forward * (def.body_length * 0.5 + def.neck_length * 0.8) + Vector3.UP * 0.5


## Whether a mouth at `m` reaches water. `water_depth`: depth of water at
## the mouth's x/z (0 or less = dry land there).
static func can_drink(m: Vector3, water_depth: float) -> bool:
	return water_depth > 0.0 and m.y - TerrainShape.SEA_LEVEL <= DRINK_HEIGHT


static func food_in_reach(m: Vector3, item_pos: Vector3, slack: float = 0.0) -> bool:
	return m.distance_to(item_pos) <= FOOD_REACH + slack


## Portions of a food a dragon gets through in `dt` seconds: it eats
## `eat_rate` points a second of whatever the food gives most of (food,
## water or, for its own species' foods, ability energy).
static func portions_per_tick(food: FoodDef, energy_per_portion: float, eat_rate: float, dt: float) -> float:
	return eat_rate * dt / maxf(maxf(food.food, food.water), maxf(energy_per_portion, 1.0))


## As `portions_per_tick`, counting only what the dragon still has room
## for: with a full ability bar its own species' food is eaten as fast as
## plain food (a hatchling cannot use its bar, so it stays full).
static func portions_per_tick_for(v: Vitals, food: FoodDef, energy_per_portion: float, eat_rate: float, dt: float) -> float:
	var most := 1.0
	if not v.food.is_full():
		most = maxf(most, food.food)
	if not v.water.is_full():
		most = maxf(most, food.water)
	if not v.energy.is_full():
		most = maxf(most, energy_per_portion)
	return eat_rate * dt / most


## Whether a dragon still has room for something this food gives (else it
## leaves the food alone).
static func wants(v: Vitals, food: FoodDef, energy_per_portion: float) -> bool:
	return (food.food > 0.0 and not v.food.is_full()) \
		or (food.water > 0.0 and not v.water.is_full()) \
		or (energy_per_portion > 0.0 and not v.energy.is_full())


## Adds what `portions` of a food give to the vitals.
static func take_in(v: Vitals, food: FoodDef, energy_per_portion: float, portions: float) -> float:
	var fed := v.food.add(food.food * portions)
	v.water.add(food.water * portions)
	v.energy.add(energy_per_portion * portions)
	return fed

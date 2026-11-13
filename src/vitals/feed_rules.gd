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

class_name YoungSenses
extends RefCounted
## What a young dragon of a player's nest knows this tick. Filled by
## BroodService, read by YoungBrain.

## Where it is, its heading (rad) and whether it stands (or swims) rather
## than flies.
var position := Vector3.ZERO
var yaw := 0.0
var on_ground := true
## What its stage lets it do: still an egg, fly, follow a parent, leave.
var is_egg := false
var can_fly := false
var follows := false
var leaves := false
## Food it eats lying in the nest or near it: its item id (0 = none), its
## place, and whether its mouth reaches it now.
var food_id := 0
var food_pos := Vector3.INF
var food_in_reach := false
## Its parent (the player) when near enough to follow: net id (0 = none),
## place, and whether it is flying.
var parent_id := 0
var parent_pos := Vector3.INF
var parent_airborne := false
## The player that ordered it (OrderRules): its dragon's net id (0 = not
## in the game), where it is and whether it flies.
var owner_id := 0
var owner_pos := Vector3.INF
var owner_airborne := false
## Told to attack: the dragon it fights (as MotherSenses) or the animal or
## human it goes for.
var foe_id := 0
var foe_pos := Vector3.INF
var foe_airborne := false
var foe_in_claw := false
var foe_in_bite := false
var foe_in_ability := false
var ability_ready := false
var threat_id := 0
var threat_pos := Vector3.INF
var threat_in_reach := false
var claw_ready := true
var bite_ready := true

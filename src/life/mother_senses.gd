class_name MotherSenses
extends RefCounted
## What a mother knows this tick. Filled by MotherService, read by
## MotherBrain.

## Where she is, her heading (rad) and whether she is on the ground (or
## swimming) rather than flying.
var position := Vector3.ZERO
var yaw := 0.0
var on_ground := true
## Dragons of her nest in a stage she feeds (eggs too).
var young := 0
## Those of them that eat (not eggs).
var eaters := 0
## Those of them with room for their next share (MotherBrain.is_hungry).
var hungry := 0
## Food she brought earlier still lies at the nest.
var food_waiting := false
## An animal near the nest to drive off: its id (0 = none) and place.
var threat_id := 0
var threat_pos := Vector3.INF
## Her claw can strike again, and a strike now would hit the threat.
var claw_ready := true
var threat_in_reach := false
## Her teeth can strike again.
var bite_ready := true
## A dragon to fight (MotherService picks it with
## AggressionRules.guards_against): its net id (0 = none) and place,
## whether it is up in the air, and whether a claw strike, a bite or her
## ability now would reach it.
var foe_id := 0
var foe_pos := Vector3.INF
var foe_airborne := false
var foe_in_claw := false
var foe_in_bite := false
var foe_in_ability := false
## Her ability bar (and the time since her last shot) allows the ability.
var ability_ready := false
## The player that gave it orders (a mate): its dragon's net id (0 = not
## in the game, dead), where it is and whether it flies.
var owner_id := 0
var owner_pos := Vector3.INF
var owner_airborne := false

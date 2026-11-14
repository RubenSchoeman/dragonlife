class_name WildSenses
extends RefCounted
## What a wild dragon knows this tick. Filled by WildDragonService, read by
## WildBrain.

## Where it is, its heading (rad) and whether it is on the ground (or
## swimming) rather than flying.
var position := Vector3.ZERO
var yaw := 0.0
var on_ground := true
## An animal in its territory to hunt (its service looks only while it
## wants food): its id (0 = none) and place, and whether a claw strike or
## a bite now would reach it.
var prey_id := 0
var prey_pos := Vector3.INF
var prey_in_claw := false
var prey_in_bite := false
## Its claw and its bite can strike again.
var claw_ready := true
var bite_ready := true
## A corpse lying in its territory: its id (0 = none) and place, how far
## from it the dragon must stand for its lowered mouth to be over it (m),
## and whether the mouth reaches it now.
var food_id := 0
var food_pos := Vector3.INF
var food_stand := 3.0
var food_in_reach := false
## Its drinking place in the shallows of the nearest water (INF = none
## near, or not found yet), and whether its lowered mouth reaches water now.
var water := Vector3.INF
var can_drink := false
## Its own health as a share of the full bar (0..1).
var health := 1.0
## The dragon that matters most to it now (its service picks it with
## AggressionRules): its net id (0 = none) and place, its body size over
## this one's, whether it hurt this one lately, whether it is up in the
## air, and whether a claw strike, a bite or the ability now would reach it.
var foe_id := 0
var foe_pos := Vector3.INF
var foe_ratio := 1.0
var foe_provoked := false
var foe_airborne := false
var foe_in_claw := false
var foe_in_bite := false
var foe_in_ability := false
## Its ability bar (and the time since its last shot) allows the ability.
var ability_ready := false
## Its mate (WildBrain.mate): where it is (INF = not known) and whether it
## is up in the air.
var mate_pos := Vector3.INF
var mate_airborne := false

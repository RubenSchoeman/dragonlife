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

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
## Food she brought earlier still lies at the nest.
var food_waiting := false
## An animal near the nest to drive off: its id (0 = none) and place.
var threat_id := 0
var threat_pos := Vector3.INF
## Her claw can strike again, and how far it reaches from where she stands (m).
var claw_ready := true
var claw_reach := 5.0

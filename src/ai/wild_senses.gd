class_name WildSenses
extends RefCounted
## What a wild dragon knows this tick. Filled by WildDragonService, read by
## WildBrain.

## Where it is, its heading (rad) and whether it is on the ground (or
## swimming) rather than flying.
var position := Vector3.ZERO
var yaw := 0.0
var on_ground := true

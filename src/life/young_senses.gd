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

class_name Projectile
extends RefCounted
## One shot in flight (rock spit). The server's are real; clients replay
## the same flight from the launch for the picture.

var id := 0
var ability: AbilityDef
## Net id of the dragon that shot it.
var owner_id := 0
var position := Vector3.ZERO
var velocity := Vector3.ZERO
## Seconds in flight.
var age := 0.0
## Hit the ground (or flew too long); removed after this tick.
var done := false
var landed := false

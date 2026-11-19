class_name Projectile
extends RefCounted
## One shot in flight (rock spit, an arrow, a catapult stone). The server's
## are real; clients replay the same flight from the launch for the picture.

var id := 0
var ability: AbilityDef
## Net id of the dragon that shot it (0: not a dragon).
var owner_id := 0
## Id of the creature (archer, catapult) that shot it (0: none). A shot
## without a dragon owner hurts only dragons. See docs/design/siege.md.
var creature_id := 0
## The castle its shooter belongs to (a garrison's): the shot flies through
## that castle's walls (CastleWallService.stops_shot).
var castle := &""
## Shot by a human player (`owner_id` is its body; server). It hits animals
## and the dragons it may hurt, never its friends; it makes no crater.
var human_shooter := false
## Its damage (≥ 0: a human player's draw; < 0: the ability's own).
var damage := -1.0
var position := Vector3.ZERO
var velocity := Vector3.ZERO
## Seconds in flight.
var age := 0.0
## Hit the ground (or flew too long); removed after this tick.
var done := false
var landed := false


## Shot by a dragon (else by a human, a siege engine or the console).
func by_dragon() -> bool:
	return owner_id != 0 and not human_shooter


## Shot by a player's or NPC's body (a dragon or a human player): it hits
## animals too.
func hits_animals() -> bool:
	return owner_id != 0

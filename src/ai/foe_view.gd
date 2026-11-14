class_name FoeView
extends RefCounted
## What an NPC dragon knows this tick of the dragon it is busy with (made
## by NpcFight.look; its service copies it into its brain's senses).

## The other dragon's net id (0 = none) and place.
var id := 0
var pos := Vector3.INF
## Its body size over this one's (AggressionRules.size_ratio).
var ratio := 1.0
## It hurt this one lately.
var provoked := false
## It is up in the air.
var airborne := false
## A claw strike, a bite or the ability now would reach it.
var in_claw := false
var in_bite := false
var in_ability := false
## The ability bar (and the time since the last shot) allows the ability.
var ability_ready := false
## Where the head must look to aim at it (world yaw, NAN = no ability;
## pitch).
var aim_yaw := NAN
var aim_pitch := 0.0

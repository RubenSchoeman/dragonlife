class_name Mother
extends RefCounted
## One mother dragon on the server: her Dragon node (owner 0), her brain and
## her pilot. Run by MotherService.

var species: DragonDef
var dragon: Dragon
## Her record as an NPC dragon (health, effects, who hurt her).
var npc: NpcDragon
var brain: MotherBrain
var pilot: NpcPilot
## The food item in her mouth (0 = none).
var item_id := 0
## Server tick when her claw can strike again.
var claw_ready_tick := 0
## The animal she is driving off (creature id; 0 = none), looked up a few
## times a second.
var threat_id := 0
var food_waiting := false
## For the `mother` command and tests.
var deliveries := 0
var claws := 0
var kills := 0


func describe() -> String:
	var p := dragon.global_position
	return "%s mother (dragon %d) %s at (%.0f, %.0f, %.0f), %.0f m from the nest; health %.0f/%.0f; next trip %s; %d deliveries, %d claw strikes, %d kills" % [
			species.id, dragon.net_id, brain.state_name(), p.x, p.y, p.z, Vector2(p.x - brain.nest.x, p.z - brain.nest.z).length(),
			dragon.vitals.health.value, dragon.vitals.health.max_value,
			"due" if brain.hours_until_feed() <= 0.0 else "in %.1f h" % brain.hours_until_feed(), deliveries, claws, kills]

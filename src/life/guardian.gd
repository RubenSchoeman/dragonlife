class_name Guardian
extends RefCounted
## One guardian of a nest on the server: a mother at her species' nest
## (MotherService) or a player's mate at the player's built nest
## (MateService). Its Dragon node (owner 0), its brain and its pilot.
## See docs/design/nesting.md, "The mate".

var species: DragonDef
var dragon: Dragon
## Its record as an NPC dragon (health, effects, who hurt it).
var npc: NpcDragon
var brain: MotherBrain
var pilot: NpcPilot
## A mate: the id of its built nest and the name of its player ("" and 0
## for a mother).
var nest_id := 0
var owner := ""
## The food item in its mouth (0 = none).
var item_id := 0
## The animal it is driving off (creature id; 0 = none), looked up a few
## times a second.
var threat_id := 0
var food_waiting := false
## The dragon it fights (net id; 0 = none), looked up a few times a second.
var foe_id := 0
## Told to attack: the hostile it goes for (HostileRules key; 0 = none).
var hostile := 0
## For the `mother` and `mate` commands and tests.
var deliveries := 0


func is_mate() -> bool:
	return owner != ""


func describe() -> String:
	var p := dragon.global_position
	return "%s %s (dragon %d) %s at (%.0f, %.0f, %.0f), %.0f m from the nest; health %.0f/%.0f; next trip %s; %d deliveries, %d claw strikes, %d bites, %d kills, %d fights%s" % [
			species.id, "mate of %s" % owner if is_mate() else "mother", dragon.net_id, brain.state_name(), p.x, p.y, p.z,
			Vector2(p.x - brain.nest.x, p.z - brain.nest.z).length(), dragon.vitals.health.value, dragon.vitals.health.max_value,
			"due" if brain.hours_until_feed() <= 0.0 else "in %.1f h" % brain.hours_until_feed(), deliveries, npc.claws, npc.bites, npc.kills, brain.fights,
			"" if brain.foe == 0 else " (now dragon %d)" % brain.foe]

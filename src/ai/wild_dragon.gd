class_name WildDragon
extends RefCounted
## One wild dragon on the server: its Dragon node (owner 0), its territory,
## its brain and its pilot. Run by WildDragonService.

var territory: Territory
var dragon: Dragon
## Its record as an NPC dragon (health, effects, who hurt it).
var npc: NpcDragon
var brain: WildBrain
var pilot: NpcPilot
## The animal it hunts and the corpse it goes to eat (creature id, item
## id; 0 = none), looked up a few times a second while it wants food.
var prey_id := 0
var food_id := 0
## The dragon that matters most to it (net id; 0 = none), looked up a few
## times a second.
var foe_id := 0
## Its drinking place in the shallows of the nearest water (INF = none
## within reach), and how many directions were looked along for it so far.
var water := Vector3.INF
var water_scanned := 0
## Food points eaten so far (tests, the `wild` command).
var eaten := 0.0


func describe() -> String:
	var p := dragon.global_position
	return "%d: wild %s %s %s at (%.0f, %.0f, %.0f), %.0f m from its lair (%.0f, %.0f); health %.0f/%.0f; hunger %.0f %%, thirst %.0f %%; next round %s; %d rounds, %d hunts, %d kills, %d meals, %d drinks; %d warnings, %d attacks, %d flights%s; water %s%s%s" % [
			dragon.net_id, territory.species.id, territory.stage.id, brain.state_name(), p.x, p.y, p.z,
			Territories.flat(p, territory.lair), territory.lair.x, territory.lair.z,
			dragon.vitals.health.value, dragon.vitals.health.max_value, brain.hunger * 100.0, brain.thirst * 100.0,
			"now" if brain.state == WildBrain.State.PATROL else "in %.1f h" % maxf(brain.hours_to_patrol, 0.0), brain.patrols,
			brain.hunts, npc.kills, brain.meals, brain.drinks, brain.warnings, brain.attacks, brain.flees,
			"" if foe_id == 0 else " (minds dragon %d)" % foe_id,
			"none near" if water == Vector3.INF else "%.0f m from the lair" % Territories.flat(water, territory.lair),
			"" if territory.from_seed else " (made by the console)", courtship()]


## How a courtship stands ("" = none).
func courtship() -> String:
	if brain.mate != 0:
		return "; follows its mate, dragon %d" % brain.mate
	if brain.suitor == 0:
		return ""
	return "; courted by dragon %d: interest %.0f %%, %d displays, %d gifts" % [brain.suitor, brain.interest * 100.0, brain.displays_seen, brain.gifts]

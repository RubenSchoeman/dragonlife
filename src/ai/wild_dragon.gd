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


func describe() -> String:
	var p := dragon.global_position
	return "%d: wild %s %s %s at (%.0f, %.0f, %.0f), %.0f m from its lair (%.0f, %.0f); health %.0f/%.0f; next round %s; %d rounds%s" % [
			dragon.net_id, territory.species.id, territory.stage.id, brain.state_name(), p.x, p.y, p.z,
			Territories.flat(p, territory.lair), territory.lair.x, territory.lair.z,
			dragon.vitals.health.value, dragon.vitals.health.max_value,
			"now" if brain.state != WildBrain.State.REST else "in %.1f h" % maxf(brain.hours_to_patrol, 0.0), brain.patrols,
			"" if territory.from_seed else " (made by the console)"]

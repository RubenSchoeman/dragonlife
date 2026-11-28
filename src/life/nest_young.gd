class_name NestYoung
extends RefCounted
## One egg or young dragon of a player's built nest in the game, on the
## server (BroodService): its record's place (nest and id), its Dragon node
## (owner 0), its brain and its pilot. Its record (BuiltNest.young) holds
## what is kept while it is out of the game and saved.
## See docs/design/nesting.md, "Eggs, incubation and young".

var nest_id := 0
var young_id := 0
## Name of the player whose nest it is.
var owner := ""
var dragon: Dragon
var npc: NpcDragon
var brain: YoungBrain
var pilot: NpcPilot
## The species of the parent it did not take its body from (itself when
## pure): it eats the young foods of both (LineageRules).
var kin: DragonDef
## Food item it goes for (0 = none) and whether a parent is near enough to
## follow (net id; 0 = none), looked up a few times a second.
var food_id := 0
var parent_id := 0
## A breath of its own species warmed it this tick (AbilityService).
var breathed := false
## Its owner was told it is getting cold (until it is warm again).
var warned_cold := false
## Why it died, for the HUD line: "cold", "starved" or "" (killed).
var cause := ""
## It is grown and leaving: its record is already gone from the nest.
var leaving := false
## Told to attack: the hostile it goes for (HostileRules key; 0 = none).
var hostile := 0
var leave_seconds := 0.0
## Food it has eaten (tests).
var eaten := 0.0


func key() -> String:
	return "%d:%d" % [nest_id, young_id]


func describe(rec: Dictionary) -> String:
	var p := dragon.global_position
	var text := "%s %s %d (dragon %d) %s at (%.0f, %.0f, %.0f), day %.2f, health %.0f/%.0f" % [dragon.species.id, dragon.stage.id, young_id,
			dragon.net_id, brain.state_name(), p.x, p.y, p.z, dragon.age_days, dragon.vitals.health.value, dragon.vitals.health.max_value]
	if dragon.is_egg():
		return text + ", warmth %d %%" % roundi(float(rec.get("warmth", 1.0)) * 100.0)
	return text + ", hunger %d %%, ate %.0f" % [roundi(brain.hunger * 100.0), eaten]

class_name Territory
extends RefCounted
## One wild dragon's territory: the cell it fills, its lair (where the
## dragon rests) and who lives there. Worked out by Territories from the
## seed, or made by the `wild` command. See docs/design/npc_dragons.md.

## The territory cell (Territories.CELL m squares); a made-up one for a
## territory from the console.
var cell := Vector2i.ZERO
## Where its dragon rests: a point on the ground.
var lair := Vector3.ZERO
var species: DragonDef
var stage: GrowthStageDef
## How far from the lair the territory reaches (m).
var radius := 384.0
## False: made with the console, not from the seed (its death is not remembered).
var from_seed := true
## Seeds its dragon's brain.
var brain_seed := 0


func describe() -> String:
	return "%s %s, lair at (%.0f, %.0f, %.0f)" % [species.id, stage.id, lair.x, lair.y, lair.z]

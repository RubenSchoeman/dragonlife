class_name GrowthStageDef
extends Resource
## One stage of a dragon's life (`content/growth/*.tres`): from which age it
## starts and ratios on the species' numbers (DragonDef). The defaults are an
## adult (every ratio 1). Applied by GrowthRules. See
## docs/design/life_cycle.md.

@export var id: StringName
@export var display_name := ""
## Age (in-game days since the egg was laid) the stage starts at.
@export var from_day := 0.0

@export_group("Body")
## The dragon is still an egg: drawn as an egg, it cannot move (movement
## keys only rock it), eat, bite, dig or use its ability.
@export var is_egg := false
## An egg: real seconds of hatching time each rock takes off (the
## movement keys rock it GrowthRules.ROCK_RATE times a second).
@export var rock_seconds := 0.0
## Every length: body, neck, head, tail, legs, wings, horns, ridge, reaches,
## dig radius, float depth.
@export var size := 1.0
## Extra on the head length and horns (young dragons have big heads).
@export var head_scale := 1.0

@export_group("Vitals")
## Maximum health, its regen, starving and fall damage.
@export var health := 1.0
## Maximum food, water and ability bar, their drains, eat and drink rates.
@export var capacity := 1.0
## Extra on food and water drain.
@export var hunger := 1.0
## Maximum stamina and its regen.
@export var stamina := 1.0

@export_group("Abilities")
## Walk, run, swim, flap, glide, dive and brake speeds.
@export var speed := 1.0
## Bite, claw and grip damage and carrying capacity.
@export var strength := 1.0
## Bites per second when digging.
@export var dig := 1.0
## Ability damage and effect strength; 0 = the ability key does nothing.
@export var ability := 1.0
## False: cannot flap (it can only glide down).
@export var can_fly := true
## Glide sink speed.
@export var sink := 1.0
## Extra on the stamina flapping costs: young wings tire fast.
@export var flight_cost := 1.0

@export_group("Care")
## The mother brings food while her young are in this stage.
@export var mother_feeds := false
## Portions of the species' `mother_food` she brings each trip for one
## young dragon in this stage.
@export var mother_portions := 0.0
## A player starting a life in this stage starts in the species' nest
## (eggs always do).
@export var starts_in_nest := false
## A dragon in this stage may build a nest (docs/design/nesting.md).
@export var can_nest := false
## Young of a player's nest (NPCs) follow a parent in this stage instead
## of staying in the nest.
@export var follows_parent := false
## Young of a player's nest reaching this stage are grown: they leave it.
@export var leaves_nest := false

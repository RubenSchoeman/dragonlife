class_name LevellingDef
extends Resource
## The numbers of levelling (`content/levelling/default.tres`): what earns
## experience (XP) and how much XP each level needs. Read by LevelRules.
## See docs/design/levelling.md.

@export var id: StringName = &"default"

@export_group("Sources")
## XP per point of food that went into the food bar.
@export var xp_per_food := 0.25
## XP for killing an animal, per kg of its mass.
@export var xp_per_kg := 0.5
## Least XP for any animal killed.
@export var xp_min_kill := 1.0
## Most XP for one animal killed (before the hunt and human factors), so no
## single kill of a big animal (a horse) is a whole level.
@export var xp_max_kill := 50.0
## The kill XP of an animal the killer's hunt sense marked is this many
## times the plain kill's (docs/design/hunting.md).
@export var hunt_xp_factor := 2.0
## A human's kill XP is this many times an animal's of the same mass: it
## fights back, in armour (docs/design/humans.md, "Death").
@export var xp_human_factor := 1.25
## XP for killing another dragon, times the victim's stage size.
@export var xp_dragon_kill := 80.0
## XP for each whole in-game day of age reached while alive.
@export var xp_per_day := 20.0
## XP for growing into each new stage, hatching too (balance pass: a new
## player's first level came only after ~40 real minutes).
@export var xp_stage := 30.0
## XP to each parent in the game when an egg of its nest hatches.
@export var xp_hatch := 25.0
## XP to each parent in the game when a young of its nest grows up.
@export var xp_raised := 150.0

@export_group("Levels")
## Total XP for level L: level_base × (L − 1)^level_power.
@export var level_base := 60.0
@export var level_power := 1.5
## No levels after this one (XP still counts).
@export var max_level := 100
## An upgrade's `max_rank` ranks are one tier; once they are all bought the
## next ranks start the next tier, up to this many tiers (enough to spend
## every point of the last level on one upgrade).
@export var upgrade_tiers := 20
## A rank of tier t (0 = the first) counts 1 / (1 + tier_falloff × t)
## first-tier ranks: every rank still adds (the last tier's 17 % at 0.25),
## growth slows but never stops (0 = every rank the same).
@export var tier_falloff := 0.25
## Upgrade points each level gives.
@export var points_per_level := 1
## Share of its XP a dragon passes to the young it lives on as.
@export var heir_share := 0.25

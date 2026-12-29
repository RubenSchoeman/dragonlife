class_name UpgradeDef
extends Resource
## One upgrade a dragon can buy with the points its levels give
## (`content/upgrades/<id>.tres`). Each rank changes a group of the dragon's
## numbers by a ratio (0.1 = +10 % per rank), on top of its growth stage.
## Read by UpgradeRules. See docs/design/levelling.md.

## The groups an upgrade can change (the field names below).
const GROUPS: Array[StringName] = [&"health", &"stamina", &"dig", &"strength", &"ability", &"hunger", &"climb", &"senses", &"zoom", &"tail", &"sweep", &"gust", &"tempest", &"size", &"night"]

@export var id: StringName
@export var display_name := ""
@export_multiline var description := ""
## Ranks it can be bought to.
@export var max_rank := 5
## Upgrade points per rank.
@export var cost := 1
## Least level at which it can be bought.
@export var min_level := 1

@export_group("Per rank")
## Maximum health and its regeneration.
@export var health := 0.0
## Maximum stamina and its regeneration.
@export var stamina := 0.0
## Dig rate.
@export var dig := 0.0
## Bite and claw damage (not carrying).
@export var strength := 0.0
## The ability's damage and effect.
@export var ability := 0.0
## Food and water drain (negative = less hungry and thirsty).
@export var hunger := 0.0
## Fastest climb with wing beats.
@export var climb := 0.0
## The hunt sense: how long it lasts and how far it reaches; and how far
## R targets reach.
@export var senses := 0.0
## Drag in a zoom climb out of a dive (negative = keeps more speed).
@export var zoom := 0.0
## The tail sweep's damage and knock (Heavy tail).
@export var tail := 0.0
## The tail sweep's reach, and so the disc it levels (Long sweep).
@export var sweep := 0.0
## The wing gust's push and knocked-down time (Storm wings).
@export var gust := 0.0
## The wing gust's reach (Tempest).
@export var tempest := 0.0
## Night vision: how long a charge lasts (Night eyes).
@export var night := 0.0
## Body size: every length, reach and the model, as a growth stage's
## `size` does (an extra on another group: Tough hide).
@export var size := 0.0


## The per-rank change of `group` (one of GROUPS).
func per_rank(group: StringName) -> float:
	return float(get(group))

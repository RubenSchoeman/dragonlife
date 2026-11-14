class_name BroodRules
extends RefCounted
## Eggs and young of a player's built nest: when an egg may be laid, how an
## egg keeps warm, how hungry the young get and what they eat. Plain rules
## (no scene tree). See docs/design/nesting.md, "Eggs, incubation and
## young".

## Eggs in one clutch at most.
const CLUTCH_MAX := 2
## In-game days a clutch stays open for its next egg after the first.
const CLUTCH_WINDOW_DAYS := 1.0
## In-game days from the start of one clutch to the next.
const CLUTCH_WAIT_DAYS := 3.0
## Share of the layer's food bar an egg costs; it needs at least this much.
const LAY_FOOD := 0.25
## A parent within this distance (m) of an egg keeps it warm.
const WARM_RANGE := 4.0
## In-game hours a cold egg needs under a parent to be fully warm again.
const WARM_HOURS := 0.5
## A nest's worth counts between these in how long an egg keeps warm.
const WORTH_MIN := 0.25
const WORTH_MAX := 1.5
## Below this warmth the owner is told its egg is getting cold.
const COLD_WARNING := 0.35
## In-game hours from a full stomach to an empty one for a stage with
## `hunger` 1 (a hatchling's 1.5 empties it in 8 hours).
const HUNGER_HOURS := 12.0
## The young look for food from this much hunger on (0 full .. 1 empty),
## and stop eating below the second.
const HUNGRY_AT := 0.4
const ENOUGH := 0.02
## In-game hours a starving young dragon (hunger 1) takes to die from full
## health.
const STARVE_HOURS := 6.0


## Why `layer` may not lay an egg in its nest now ("" = it may). `day`:
## the world's day now; `food_share`: its food bar's share (0..1).
static func lay_refusal(stage: GrowthStageDef, dead: bool, on_ground: bool, food_share: float, has_mate: bool, n: BuiltNest, day: float) -> String:
	if dead:
		return "You are dead"
	if not stage.can_nest:
		return "Only adults lay eggs"
	if not has_mate:
		return "You need a mate to lay an egg (court a wild adult of your species)"
	if not on_ground:
		return "Land in your nest to lay"
	if food_share < LAY_FOOD:
		return "You are too hungry to lay an egg"
	if clutch_open(n, day):
		return ""
	if day - n.clutch_day < CLUTCH_WAIT_DAYS:
		return "Your next clutch is due on day %.1f" % (n.clutch_day + CLUTCH_WAIT_DAYS)
	return ""


## Whether the nest's current clutch may take another egg.
static func clutch_open(n: BuiltNest, day: float) -> bool:
	return n.clutch_laid > 0 and n.clutch_laid < CLUTCH_MAX and day - n.clutch_day < CLUTCH_WINDOW_DAYS


## Records an egg laid on `day` in the nest's clutch count.
static func count_egg(n: BuiltNest, day: float) -> void:
	if clutch_open(n, day):
		n.clutch_laid += 1
	else:
		n.clutch_day = day
		n.clutch_laid = 1


## In-game hours an egg of `species`, fully warm, keeps warm alone in a
## nest worth `worth`.
static func keep_hours(species: DragonDef, worth: float) -> float:
	return maxf(species.egg_keep_hours, 0.01) * clampf(worth, WORTH_MIN, WORTH_MAX)


## An egg's warmth (0 cold, dead .. 1) after `hours` in-game hours, kept
## warm by a parent (or a breath) or alone.
static func warmth_step(warmth: float, hours: float, warmed: bool, species: DragonDef, worth: float) -> float:
	if warmed:
		return minf(warmth + hours / WARM_HOURS, 1.0)
	return maxf(warmth - hours / keep_hours(species, worth), 0.0)


## A young dragon's hunger (0 full .. 1 empty) after `hours` in-game hours
## in `stage`.
static func hunger_step(hunger: float, hours: float, stage: GrowthStageDef) -> float:
	return minf(hunger + hours * maxf(stage.hunger, 0.0) / HUNGER_HOURS, 1.0)


## Health a starving young dragon (hunger 1) loses in `hours` in-game hours.
static func starve_damage(max_health: float, hunger: float, hours: float) -> float:
	return max_health * hours / STARVE_HOURS if hunger >= 1.0 else 0.0


## Whether the young of `species` eat `food_id` (DragonDef.young_foods;
## with none listed, the mother's food).
static func eats(species: DragonDef, food_id: StringName) -> bool:
	if species.young_foods.is_empty():
		return food_id == species.mother_food
	return species.young_foods.has(food_id)


## Where the `index`-th egg lies in a nest whose middle is `middle` (round
## the middle, 0.7 m out).
static func egg_spot(middle: Vector3, index: int) -> Vector3:
	var a := float(index) * 2.4
	return middle + Vector3(cos(a), 0.0, sin(a)) * 0.7

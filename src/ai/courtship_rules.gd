class_name CourtshipRules
extends RefCounted
## How a wild dragon takes a suitor: plain rules, no nodes. Its interest
## (0..1) rises with each display it sees (less each time) and with gifts
## dropped in front of it, both scaled by the suitor's nest; without a nest
## it never passes NO_NEST_CAP. It falls slowly with time and to nothing
## when the suitor strikes it. At 1 it accepts the suitor as its mate.
## See docs/design/nesting.md, "Courtship with a wild dragon".

## Interest the first display gives (before the nest's factor), and the
## share each further display gives of the one before.
const DISPLAY_GAIN := 0.15
const DISPLAY_FADE := 0.8
## Interest lost per in-game hour.
const DECAY_PER_HOUR := 0.05
## Without a nest interest stops here, and gains count this share.
const NO_NEST_CAP := 0.5
const NO_NEST_FACTOR := 0.5
## Gifts: a food it likes best (DragonDef.energy_foods) is worth this much
## whole, any other food MEAL_WORTH; a part of its own kind counts this
## share of the part's gift_value. Things (grass, sticks) are worth nothing.
const FAVOURITE_WORTH := 0.3
const MEAL_WORTH := 0.1
const OWN_KIND_SHARE := 0.5
## It accepts at this much interest.
const ACCEPT := 1.0


## Whether a dragon of `species` at `stage` may court one of
## `wild_species` at `wild_stage`: both grown enough to nest. Any two
## species may (Phase 31: their young may be hybrids).
static func can_court(species: DragonDef, stage: GrowthStageDef, wild_species: DragonDef, wild_stage: GrowthStageDef) -> bool:
	if species == null or wild_species == null or stage == null or wild_stage == null:
		return false
	return stage.can_nest and wild_stage.can_nest


## What the suitor's nest makes of every gain: NO_NEST_FACTOR without one,
## else 0.5 + its worth (BuiltNest.worth: 0.75 for a bare nest on a
## perfect place, 1.5 for a full one).
static func nest_factor(has_nest: bool, worth: float) -> float:
	return 0.5 + clampf(worth, 0.0, 1.0) if has_nest else NO_NEST_FACTOR


## How far interest may go.
static func cap(has_nest: bool) -> float:
	return ACCEPT if has_nest else NO_NEST_CAP


## Interest the display after `seen` earlier ones gives (before the factor).
static func display_gain(seen: int) -> float:
	return DISPLAY_GAIN * pow(DISPLAY_FADE, maxi(seen, 0))


## What a gift is worth to a dragon of `species` (before the factor).
static func gift_worth(item: FoodItem, species: DragonDef) -> float:
	if item == null or species == null:
		return 0.0
	if item.is_part():
		var part := PartDef.load_by_id(item.part)
		if part == null:
			return 0.0
		return part.gift_value * (OWN_KIND_SHARE if item.part_of == species.id else 1.0)
	if not item.is_food():
		return 0.0
	if item.dragon_type == species.id:
		return 0.0  # its own kind's body: no gift
	var whole := FAVOURITE_WORTH if species.energy_per_portion(item.def.id) > 0.0 else MEAL_WORTH
	return whole * clampf(item.left, 0.0, 1.0)


## Interest after a gain of `gain` (already scaled), held at `limit`;
## interest above the limit (a nest given up since) is not taken away.
static func add(interest: float, gain: float, limit: float) -> float:
	if interest >= limit:
		return interest
	return minf(interest + maxf(gain, 0.0), limit)


## Interest after `hours` in-game hours.
static func decay(interest: float, hours: float) -> float:
	return maxf(interest - hours * DECAY_PER_HOUR, 0.0)


static func accepts(interest: float) -> bool:
	return interest >= ACCEPT - 0.0001

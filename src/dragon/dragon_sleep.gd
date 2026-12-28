class_name DragonSleep
extends RefCounted
## Resting and sleeping while clinging (docs/design/gecko_climb.md, "Rest and
## sleep"): a climber held still for REST_DELAY rests (no stamina cost,
## stamina back); Z (the `tail` key) while resting sleeps and Z again wakes
## (elsewhere Z is still the tail sweep). Being hurt, letting go and death
## wake it too. Plain rules.

## Seconds held still on a surface before the dragon rests.
const REST_DELAY := 1.0
## Asleep: stamina and health come back this many times faster (health
## still only when fed and watered).
const RECOVERY := 2.0


## Whether a press of the tail key sleeps or wakes instead of sweeping.
static func takes_tail_key(resting: bool, asleep: bool) -> bool:
	return resting or asleep


## Asleep after a press of the tail key (server): wakes if asleep; sleeps
## if it may (clinging still, not an egg, not dead).
static func press(asleep: bool, clinging_still: bool, egg: bool, dead: bool) -> bool:
	if asleep:
		return false
	return clinging_still and not egg and not dead


## Whether a sleeper wakes this tick by itself (server): no longer clinging
## (the surface is gone, it fell) or dead.
static func wakes(mode: int, dead: bool) -> bool:
	return dead or mode != DragonMode.CLING

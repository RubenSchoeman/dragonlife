class_name SallyRules
extends RefCounted
## A castle's sally to one of its farms (docs/design/farms.md, "Phase 28",
## task 1): how many go when the farm's alarm is raised, where they stand
## at the farm, and when they march home. Plain static rules.

## A farm raises its alarm at most this often (s).
const ALARM_EVERY := 5.0
## A farmer or pen animal running from a dragon this near (m) raises it.
const ALARM_REACH := 80.0
## Sally members stand within this distance (m, flat) of the foot of the
## farm's ramp.
const AT_FARM := 10.0
## A dragon within this distance (m, flat) of the farm keeps the sally out.
const AREA := 150.0
## No dragon near the farm for this long (s): home.
const CALM := 20.0
## Out longer than this (s): home.
const MAX_SECONDS := 300.0


## Whether `party` (a Creature.raid id) is a sally's: sallies are negative,
## raids on nests positive.
static func is_sally(party: int) -> bool:
	return party < 0


## The sally's size: up to the style's `sally_max`, what the castle can
## spare (a home guard stays: RaidRules.spare); 0 for a castle that is
## cleared or has nobody left.
static func size(garrison: CastleGarrison, def: CastleDef) -> int:
	if garrison == null or def == null or garrison.is_cleared() or garrison.humans_left() <= 0:
		return 0
	return mini(maxi(def.sally_max, 0), RaidRules.spare(garrison, def))


## Whether the sally turns for home, and why ("" = not yet): half of it
## dead, no dragon near the farm for CALM s (`calm`: s since one was last
## near), or out longer than MAX_SECONDS (`out`).
static func turn_home(party_size: int, dead: int, calm: float, out: float) -> String:
	if party_size <= 0 or dead * 2 >= party_size:
		return "half the sally is dead"
	if calm >= CALM:
		return "the dragon is gone"
	if out >= MAX_SECONDS:
		return "time is up"
	return ""


## Whether a dragon at `pos` is near the farm at `farm_pos` (flat).
static func near_farm(pos: Vector3, farm_pos: Vector3) -> bool:
	return Vector2(pos.x - farm_pos.x, pos.z - farm_pos.z).length() <= AREA

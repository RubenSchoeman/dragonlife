class_name AggressionRules
extends RefCounted
## How an NPC dragon takes another dragon: by the ratio of their body
## sizes and where they are. Plain rules; WildBrain acts on them and
## WildDragonService picks the dragon that matters most with them.
## See docs/design/npc_dragons.md, "Aggression by size".

enum Stance { IGNORE, WARN, ATTACK, FLEE }

const STANCE_NAMES: Array[String] = ["ignores", "warns", "attacks", "flees"]

## The other is much smaller at or below this ratio of body sizes (other ÷
## self), much bigger at or above that one.
const SMALLER := 0.7
const BIGGER := 1.4
## A dragon this near (m) matters wherever it is.
const NEAR := 40.0
## A chase ends this many territory radii from the lair.
const CHASE_RADII := 1.5
## It notices dragons within SIGHT (m) of itself, and keeps the one it is
## busy with in mind out to KEEP_SIGHT.
const SIGHT := 120.0
const KEEP_SIGHT := 200.0
## A wild dragon that heard a mating call keeps its suitor in mind this far
## out (m): a little past the call's reach (EmoteRules.CALL_RANGE).
const SUITOR_SIGHT := 230.0
## Seconds it holds a strike against the dragon that dealt it.
const GRUDGE_SECONDS := 30.0

## A mother with young attacks any dragon that is not family within
## GUARD_RANGE (m) of her nest, whatever its size, and keeps after one she
## fights until it is GUARD_CHASE from the nest.
const GUARD_RANGE := 40.0
const GUARD_CHASE := 80.0


## Body size of `other` over that of `me` (their grown defs).
static func size_ratio(me: DragonDef, other: DragonDef) -> float:
	return other.body_length / maxf(me.body_length, 0.01)


static func is_much_smaller(ratio: float) -> bool:
	return ratio <= SMALLER


static func is_much_bigger(ratio: float) -> bool:
	return ratio >= BIGGER


## How it takes another dragon. `ratio`: size_ratio; `inside`: the other is
## inside its territory; `dist`: metres between them; `provoked`: the other
## hurt it lately; `health`: its own health as a share (0..1) and
## `flee_health` the share below which it gives up a fight.
static func stance(ratio: float, inside: bool, dist: float, provoked: bool, health: float = 1.0, flee_health: float = 0.0) -> int:
	var near := dist <= NEAR
	var matters := inside or near
	if is_much_bigger(ratio):
		return Stance.FLEE if provoked or matters else Stance.IGNORE
	if health < flee_health and (provoked or matters):
		return Stance.FLEE
	if provoked:
		return Stance.ATTACK
	if not matters:
		return Stance.IGNORE
	return Stance.ATTACK if is_much_smaller(ratio) else Stance.WARN


## Which of several dragons matters most: the higher, the more.
static func rank(p_stance: int) -> int:
	match p_stance:
		Stance.FLEE:
			return 3
		Stance.ATTACK:
			return 2
		Stance.WARN:
			return 1
	return 0


## A chase is over when hunter or hunted is this far from the lair.
static func chase_over(from_lair: float, territory_radius: float) -> bool:
	return from_lair > territory_radius * CHASE_RADII


## Whether a mother fights another dragon (one that is not family).
## `from_nest`, `from_self`: metres from her nest and from herself;
## `young`: she has young at the nest; `provoked`: it hurt her lately (then
## she needs no young, and no nest near: within KEEP_SIGHT of herself);
## `fighting`: it is the one she fights already.
static func guards_against(from_nest: float, from_self: float, young: bool, provoked: bool, fighting: bool = false) -> bool:
	if provoked and from_self <= KEEP_SIGHT:
		return true
	return young and from_nest <= (GUARD_CHASE if fighting else GUARD_RANGE)

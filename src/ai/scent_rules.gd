class_name ScentRules
extends RefCounted
## The smell of other dragons (the scent compass): how far off one is
## smelled and what its smell tells the player about it (a mood). Plain
## rules; ScentService applies them on the server, ScentCompass draws them.
## See docs/design/scent_compass.md.

enum Mood { PLAYER, FAMILY, INTERESTED, CALM, AFRAID, WARY, HOSTILE }

const MOOD_NAMES: Array[String] = ["player", "family", "might show interest", "takes no notice", "afraid of you", "warns you off", "aggressive"]

## A dragon is smelled within this distance (m), the same for every dragon
## (owner 2027-01-01: a constant, no upgrade). Wild dragons come into the
## game only within Territories.SPAWN_RADIUS (600 m); further off it is
## their lairs that smell (ScentService.lairs_for).
const RANGE := 1000.0


## What a wild dragon's smell says. `in_fight`: it warns or attacks the
## player now; `flees`: it flees from the player now; `courted`: it watches
## the player's courtship; `stance`: how it would take the player in its
## territory (AggressionRules.Stance); `may_court`: a mating call of the
## player could win it.
static func wild_mood(in_fight: bool, flees: bool, courted: bool, stance: int, may_court: bool) -> int:
	if in_fight:
		return Mood.HOSTILE
	if flees:
		return Mood.AFRAID
	if courted:
		return Mood.INTERESTED
	match stance:
		AggressionRules.Stance.ATTACK:
			return Mood.HOSTILE
		AggressionRules.Stance.FLEE:
			return Mood.AFRAID
	if may_court:
		return Mood.INTERESTED
	return Mood.WARY if stance == AggressionRules.Stance.WARN else Mood.CALM

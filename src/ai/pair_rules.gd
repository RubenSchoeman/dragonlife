class_name PairRules
extends RefCounted
## Two players pairing (Phase 10 task 7): two adults of one species that
## display to each other (each within ANSWER_SECONDS of the other's
## display) within PAIR_RANGE, near a nest one of them owns, become a pair:
## that nest is theirs together. Plain rules (no scene tree).
## See docs/design/nesting.md, "Courtship between players".

## The two must stand within this distance of each other (m).
const PAIR_RANGE := 10.0
## And one of them within this distance of the nest (m), which is theirs.
const NEST_RANGE := 25.0
## A display answers another made at most this long before (s).
const ANSWER_SECONDS := 8.0


## The nest the pair would share: the nearer of their nests within
## NEST_RANGE of its owner (null = none).
static func home_of(a: PairSide, b: PairSide) -> BuiltNest:
	var best: BuiltNest = null
	var best_d := NEST_RANGE
	for s: PairSide in [a, b]:
		if s.nest != null and s.nest_distance <= best_d:
			best = s.nest
			best_d = s.nest_distance
	return best


## Why `a` and `b`, `apart` metres apart, may not pair ("" = they may).
static func refusal(a: PairSide, b: PairSide, apart: float) -> String:
	if a.dead or b.dead:
		return "Only the living pair"
	if not CourtshipRules.can_court(a.species, a.stage, b.species, b.stage):
		return "Only two grown dragons of one species pair"
	if apart > PAIR_RANGE:
		return "Come within %d m of each other" % roundi(PAIR_RANGE)
	for s: PairSide in [a, b]:
		if s.nest != null and s.nest.has_partner():
			return "%s shares a nest already" % s.name
		if s.has_mate or (s.nest != null and s.nest.has_mate()):
			return "%s has a mate already" % s.name
	var home := home_of(a, b)
	if home == null:
		return "Pair at a nest one of you built (within %d m of it)" % roundi(NEST_RANGE)
	for s: PairSide in [a, b]:
		if s.nest != null and s.nest != home and not s.nest.young.is_empty():
			return "%s's nest holds %s: it cannot be given up" % [s.name, s.nest.describe_young()]
	return ""


## Whether a display at `now` (s) answers one made at `then` (s; negative =
## never).
static func answers(now: float, then: float) -> bool:
	return then >= 0.0 and now - then <= ANSWER_SECONDS


## The HUD lines for one of a new pair (`other`: the other's name; `moved`:
## its own nest was given up for the shared one).
static func paired_lines(other: String, moved: bool) -> PackedStringArray:
	var lines := PackedStringArray(["You and %s are a pair! The nest is yours together." % other])
	if moved:
		lines.append("Your old nest is given up.")
	lines.append("Either of you may lay (hold the nest key at the nest); keep the eggs warm and feed the young together.")
	return lines

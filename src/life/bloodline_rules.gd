class_name BloodlineRules
extends RefCounted
## What becomes of a player whose dragon died: it lives on as the oldest of
## its nest's eggs and young (the heir) if one is alive, else it starts a
## new line as a new egg in its species' nest and its built nest is given
## up. Plain rules (no scene tree). See docs/design/nesting.md, "Bloodline".

## Generation of a player at the start of a line.
const FIRST := 1


## Index in `young` (BuiltNest.young records) of the heir: the oldest of
## `species_id` (by age; the lowest id among equals). -1 = none.
static func heir_index(young: Array[Dictionary], species_id: StringName) -> int:
	var best := -1
	for i in young.size():
		var rec := young[i]
		if StringName(str(rec.get("species", ""))) != species_id:
			continue
		if best < 0 or _older(rec, young[best]):
			best = i
	return best


static func _older(a: Dictionary, b: Dictionary) -> bool:
	var age_a := float(a.get("age", 0.0))
	var age_b := float(b.get("age", 0.0))
	if not is_equal_approx(age_a, age_b):
		return age_a > age_b
	return int(a.get("id", 0)) < int(b.get("id", 0))


## The generation after a death: one more when the player lives on as its
## young, the first of a new line otherwise.
static func next_generation(generation: int, continued: bool) -> int:
	return maxi(generation, FIRST) + 1 if continued else FIRST


## Share (0..1) of the food bar of a player taking over a young dragon of
## this hunger (0 full .. 1 starving). An egg is never hungry.
static func food_share(hunger: float, is_egg: bool) -> float:
	return 1.0 if is_egg else clampf(1.0 - hunger, 0.0, 1.0)


## The HUD lines for a player that lives on as its young (`stage`: the
## heir's stage; `mate`: the nest has one; `partner`: the player it shared
## the nest with, "" = none).
static func continue_lines(stage: GrowthStageDef, generation: int, mate: bool, partner: String = "") -> PackedStringArray:
	var what := "egg" if stage.is_egg else ("young " + (stage.display_name.to_lower() if stage.display_name != "" else String(stage.id)))
	var lines := PackedStringArray(["You live on as your %s: generation %d." % [what, generation]])
	if partner != "" and stage.is_egg:
		lines.append("%s still keeps the nest: it must keep you warm." % partner)
	elif partner != "" and stage.mother_feeds:
		lines.append("%s still keeps the nest: it must feed you." % partner)
	elif mate and stage.is_egg:
		lines.append("Your mate still guards the nest.")
	elif mate and stage.mother_feeds:
		lines.append("Your mate still guards the nest and feeds you.")
	return lines


## The HUD lines for a player that starts a new line as `start` (`in_nest`:
## in its species' nest; `had_nest`: it had a built nest, given up or, with
## `kept_by` (the other of its pair), left to it; `generations`: how long
## the line was).
static func new_line_lines(start: GrowthStageDef, species: DragonDef, in_nest: bool, had_nest: bool, generations: int, kept_by: String = "") -> PackedStringArray:
	var lines := PackedStringArray()
	if had_nest:
		lines.append("You left no young.")
	var stage := "a new egg" if start.is_egg else "a new " + (start.display_name.to_lower() if start.display_name != "" else String(start.id))
	var where := " in the %ss' nest" % species.display_name.to_lower() if in_nest else ""
	lines.append("You start again as %s%s." % [stage, where])
	if generations > FIRST:
		lines.append("Your line ended after %d generations." % generations)
	if had_nest and kept_by != "":
		lines.append("Your nest stays with %s." % kept_by)
	elif had_nest:
		lines.append("Your nest is given up.")
	return lines

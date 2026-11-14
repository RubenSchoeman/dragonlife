class_name NestRules
extends RefCounted
## How good a spot is for a species' nest: one line per requirement of its
## NestDef, each scored 0..1 against a NestSurvey (1 inside the wanted range,
## falling in a straight line to 0 over a margin outside it). The nest's
## quality is the lowest score: the weakest point decides. Plain rules, no
## scene tree. See docs/design/nesting.md.

## A nest may be built where the quality is at least this.
const MIN_QUALITY := 0.5
## How far outside the wanted range a value still scores above 0.
const TEMPERATURE_MARGIN := 0.3
const ENCLOSURE_MARGIN := 0.3
const DEPTH_MARGIN := 3.0
## Water: the allowed distance again, times this.
const WATER_MARGIN := 0.5
## Nests keep at least this far apart (m): built ones and the species' nests.
const SPACING := 25.0


## 1 inside [lo, hi], falling to 0 at `margin` outside it.
static func range_score(value: float, lo: float, hi: float, margin: float) -> float:
	if value >= lo and value <= hi:
		return 1.0
	var off := lo - value if value < lo else value - hi
	return clampf(1.0 - off / maxf(margin, 0.0001), 0.0, 1.0)


## The biomes a nest of `species` may be in.
static func wanted_biomes(def: NestDef, species: DragonDef) -> Array[StringName]:
	return def.biomes if not def.biomes.is_empty() else species.home_biomes


## One entry per requirement the def makes: {"name": String, "score":
## float, "text": String (what was measured and, when it is not good, what
## is wanted)}. A def that asks for nothing gives no lines.
static func report(def: NestDef, species: DragonDef, s: NestSurvey) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var biomes := wanted_biomes(def, species)
	if not biomes.is_empty():
		var ok := biomes.has(s.biome)
		out.append(_line("Land", 1.0 if ok else 0.0, String(s.biome) if ok else "%s: wants %s" % [s.biome, " or ".join(PackedStringArray(biomes))]))
	if def.temperature_min > -50.0 or def.temperature_max < 50.0:
		var score := range_score(s.temperature, def.temperature_min, def.temperature_max, TEMPERATURE_MARGIN)
		var text := "%.2f" % s.temperature
		if score < 1.0:
			text = "too cold (%.2f, wants %.2f or more)" % [s.temperature, def.temperature_min] if s.temperature < def.temperature_min \
					else "too warm (%.2f, wants %.2f or less)" % [s.temperature, def.temperature_max]
		out.append(_line("Warmth", score, text))
	if def.enclosure_min > 0.0 or def.enclosure_max < 1.0:
		var score := range_score(s.enclosure, def.enclosure_min, def.enclosure_max, ENCLOSURE_MARGIN)
		var text := "%d %% enclosed" % roundi(s.enclosure * 100.0)
		if score < 1.0:
			text = "too open (%d %% enclosed, wants %d %%)" % [roundi(s.enclosure * 100.0), roundi(def.enclosure_min * 100.0)] if s.enclosure < def.enclosure_min \
					else "too closed in (%d %% enclosed, wants at most %d %%)" % [roundi(s.enclosure * 100.0), roundi(def.enclosure_max * 100.0)]
		out.append(_line("Shelter", score, text))
	if def.depth_min > 0.0 or def.depth_max < 10000.0:
		var score := range_score(s.depth, def.depth_min, def.depth_max, DEPTH_MARGIN)
		var text := "%.1f m down" % s.depth
		if score < 1.0:
			text = "not deep enough (%.1f m down, wants %.0f m)" % [s.depth, def.depth_min] if s.depth < def.depth_min \
					else "too deep (%.1f m down, wants at most %.0f m)" % [s.depth, def.depth_max]
		out.append(_line("Depth", score, text))
	if def.water_max < NestSurvey.WATER_LIMIT * 4.0:
		var score := range_score(s.water, 0.0, def.water_max, def.water_max * WATER_MARGIN)
		var text := "%.0f m away" % s.water
		if is_inf(s.water):
			text = "none within %.0f m" % search_reach(def)
		elif score < 1.0:
			text = "too far (%.0f m, wants %.0f m)" % [s.water, def.water_max]
		out.append(_line("Water", score, text))
	return out


## How far water must be looked for to score a spot for `def`.
static func search_reach(def: NestDef) -> float:
	return minf(def.water_max * (1.0 + WATER_MARGIN), NestSurvey.WATER_LIMIT)


## The lowest score of a report (1 for an empty one).
static func quality(lines: Array[Dictionary]) -> float:
	var q := 1.0
	for line in lines:
		q = minf(q, float(line["score"]))
	return q


static func is_buildable(lines: Array[Dictionary]) -> bool:
	return quality(lines) >= MIN_QUALITY


## The report as text, one requirement per line, the verdict last.
static func describe(lines: Array[Dictionary]) -> PackedStringArray:
	var out := PackedStringArray()
	for line in lines:
		var score := float(line["score"])
		out.append("%s: %s%s" % [line["name"], line["text"], "" if score >= 1.0 else " (%d %%)" % roundi(score * 100.0)])
	var q := quality(lines)
	out.append("Nesting place: %d %%. %s" % [roundi(q * 100.0), "Good enough to build." if q >= MIN_QUALITY else "Not good enough (needs %d %%)." % roundi(MIN_QUALITY * 100.0)])
	return out


## Why a dragon may not build at all ("" = it may): too young, dead, not
## standing. `grounded`: on its feet on the ground; `carrying`: something
## in its mouth.
static func builder_refusal(stage: GrowthStageDef, dead: bool, grounded: bool, carrying: bool) -> String:
	if dead:
		return "A dead dragon builds nothing"
	if stage == null or not stage.can_nest:
		return "Too young to build a nest"
	if not grounded:
		return "Stand on the ground to build a nest"
	if carrying:
		return "Put down what you carry first"
	return ""


static func _line(p_name: String, score: float, text: String) -> Dictionary:
	return {"name": p_name, "score": score, "text": text}

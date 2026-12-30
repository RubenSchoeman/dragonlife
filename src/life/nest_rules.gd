class_name NestRules
extends RefCounted
## How good a spot is for a species' nest: one line per requirement of its
## NestDef, each scored 0..1 against a NestSurvey (1 inside the wanted range,
## falling in a straight line to 0 over a margin outside it). The nest's
## quality is the lowest score: the weakest point decides. Plain rules, no
## scene tree. See docs/design/nesting.md.

## A nest may be built where the quality is at least this.
const MIN_QUALITY := 0.5
## The shelter line's text in an ancient tree's crown.
const IN_TREE := "in an ancient tree's crown"
## The land, warmth and water lines' text in the crown of an ancient tree of
## the species' own land.
const OWN_TREE := "its own land's ancient tree"
## How far outside the wanted range a value still scores above 0.
const TEMPERATURE_MARGIN := 0.3
const ENCLOSURE_MARGIN := 0.3
const DEPTH_MARGIN := 3.0
## Water: the allowed distance again, times this.
const WATER_MARGIN := 0.5
## Flatness: metres over `flatness_max` still scoring above 0; under this
## share of it the ground reads "Flat".
const FLATNESS_MARGIN := 1.0
const FLAT_SHARE := 0.5
## Nests keep at least this far apart (m): built ones and the species' nests.
const SPACING := 25.0
## A thing dropped this close to a nest's middle (m, level; the outside of
## its ring of sticks) and within RING_HEIGHT of its floor is taken in.
const RING_REACH := 3.6
const RING_HEIGHT := 3.0
## Without any of its wanted materials a nest is worth this share of its
## site's quality; with all of them, the whole (task 2).
const BARE_SHARE := 0.5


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
	# The crown of an ancient tree of the species' own land: a home for it
	# whatever the land round the tree is like (owner request 2026-12-30;
	# docs/design/ancient_trees.md, "Nests in every kind's tree").
	var own_tree := in_own_tree(def, species, s)
	if not biomes.is_empty():
		if own_tree:
			out.append(_line("Land", 1.0, "%s (%s)" % [s.tree_biome, OWN_TREE]))
		else:
			var ok := biomes.has(s.biome)
			out.append(_line("Land", 1.0 if ok else 0.0, String(s.biome) if ok else "%s: wants %s" % [s.biome, " or ".join(PackedStringArray(biomes))]))
	if own_tree and (def.temperature_min > -50.0 or def.temperature_max < 50.0):
		out.append(_line("Warmth", 1.0, OWN_TREE))
	elif def.temperature_min > -50.0 or def.temperature_max < 50.0:
		var score := range_score(s.temperature, def.temperature_min, def.temperature_max, TEMPERATURE_MARGIN)
		var text := "%.2f" % s.temperature
		if score < 1.0:
			text = "too cold (%.2f, wants %.2f or more)" % [s.temperature, def.temperature_min] if s.temperature < def.temperature_min \
					else "too warm (%.2f, wants %.2f or less)" % [s.temperature, def.temperature_max]
		out.append(_line("Warmth", score, text))
	if s.in_ancient_tree and (def.enclosure_min > 0.0 or def.enclosure_max < 1.0 or def.depth_min > 0.0 or def.depth_max < 10000.0):
		# An ancient tree's crown shelters every kind (docs/design/ancient_trees.md, decision 8).
		out.append(_line("Shelter", 1.0, IN_TREE))
	elif def.enclosure_min > 0.0 or def.enclosure_max < 1.0:
		var score := range_score(s.enclosure, def.enclosure_min, def.enclosure_max, ENCLOSURE_MARGIN)
		var text := "%d %% enclosed" % roundi(s.enclosure * 100.0)
		if score < 1.0:
			text = "too open (%d %% enclosed, wants %d %%)" % [roundi(s.enclosure * 100.0), roundi(def.enclosure_min * 100.0)] if s.enclosure < def.enclosure_min \
					else "too closed in (%d %% enclosed, wants at most %d %%)" % [roundi(s.enclosure * 100.0), roundi(def.enclosure_max * 100.0)]
		out.append(_line("Shelter", score, text))
	if not s.in_ancient_tree and (def.depth_min > 0.0 or def.depth_max < 10000.0):
		var score := range_score(s.depth, def.depth_min, def.depth_max, DEPTH_MARGIN)
		var text := "%.1f m down" % s.depth
		if score < 1.0:
			text = "not deep enough (%.1f m down, wants %.0f m)" % [s.depth, def.depth_min] if s.depth < def.depth_min \
					else "too deep (%.1f m down, wants at most %.0f m)" % [s.depth, def.depth_max]
		out.append(_line("Depth", score, text))
	if def.flatness_max < 100.0:
		var score := range_score(s.flatness, 0.0, def.flatness_max, FLATNESS_MARGIN)
		var text := "flat (%.1f m)" % s.flatness
		if score < 1.0:
			text = "too uneven (%.1f m, wants at most %.1f m): sweep it with your tail [%s]" % [s.flatness, def.flatness_max, InputDefaults.key_name("tail")]
		elif s.flatness > def.flatness_max * FLAT_SHARE:
			text = "a little uneven (%.1f m)" % s.flatness
		out.append(_line("Flatness", score, text))
	if own_tree and def.water_max < NestSurvey.WATER_LIMIT * 4.0:
		out.append(_line("Water", 1.0, OWN_TREE))
	elif def.water_max < NestSurvey.WATER_LIMIT * 4.0:
		var score := range_score(s.water, 0.0, def.water_max, def.water_max * WATER_MARGIN)
		var text := "%.0f m away" % s.water
		if is_inf(s.water):
			text = "none within %.0f m" % search_reach(def)
		elif score < 1.0:
			text = "too far (%.0f m, wants %.0f m)" % [s.water, def.water_max]
		out.append(_line("Water", score, text))
	return out


## Whether the survey's spot is in the crown of an ancient tree growing in
## one of the biomes a nest of `species` may be in (any tree when it may be
## in any biome): its land, warmth and water count as met.
static func in_own_tree(def: NestDef, species: DragonDef, s: NestSurvey) -> bool:
	if not s.in_ancient_tree:
		return false
	var biomes := wanted_biomes(def, species)
	return biomes.is_empty() or biomes.has(s.tree_biome)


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


# --- Materials and comfort (task 2) -----------------------------------------

## Share (0..1) of the wanted materials the nest holds: every wanted piece
## counts the same, pieces beyond the wanted count do not count. A species
## that wants nothing is always comfortable.
static func comfort(def: NestDef, materials: Dictionary) -> float:
	var wanted := 0
	var have := 0
	for id: Variant in def.materials:
		var want := int(def.materials[id])
		wanted += want
		have += mini(int(materials.get(String(id), 0)), want)
	return 1.0 if wanted <= 0 else float(have) / float(wanted)


## What a nest is worth to later tasks (courtship, incubation): the site's
## quality, scaled from BARE_SHARE (bare) to 1 (fully furnished).
static func nest_quality(site_quality: float, p_comfort: float) -> float:
	return site_quality * (BARE_SHARE + (1.0 - BARE_SHARE) * clampf(p_comfort, 0.0, 1.0))


## How many more of `material` the nest takes (0 = it wants none, or has
## enough).
static func still_wanted(def: NestDef, materials: Dictionary, material: StringName) -> int:
	var want := int(def.materials.get(material, def.materials.get(String(material), 0)))
	return maxi(want - int(materials.get(String(material), 0)), 0)


## Whether something at `point` lies inside the ring of a nest whose floor
## middle is `nest_position`.
static func inside_ring(nest_position: Vector3, point: Vector3) -> bool:
	var flat := Vector2(point.x - nest_position.x, point.z - nest_position.z).length()
	return flat <= RING_REACH and absf(point.y - nest_position.y) <= RING_HEIGHT


## Name of a material for the HUD (a part's or thing's display name).
static func material_name(material: StringName) -> String:
	var part := PartDef.load_by_id(material)
	if part != null and part.display_name != "":
		return part.display_name
	var thing := ThingDef.load_by_id(material)
	if thing != null and thing.display_name != "":
		return thing.display_name
	return String(material).capitalize()


## One line per wanted material, "Sticks 2 / 6" (sorted by id), for the HUD.
static func describe_materials(def: NestDef, materials: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var ids: Array[String] = []
	for id: Variant in def.materials:
		ids.append(String(id))
	ids.sort()
	for id: String in ids:
		var want := int(def.materials.get(StringName(id), def.materials.get(id, 0)))
		var have := int(materials.get(id, 0))
		out.append("%s %d / %d" % [material_name(StringName(id)), mini(have, want), want])
	return out

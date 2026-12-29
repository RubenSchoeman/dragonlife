class_name UpgradeRules
extends RefCounted
## Upgrades: what the ranks bought do to a dragon's numbers, and whether
## another rank may be bought. Plain rules (no scene tree). `ranks` is
## id -> rank (Experience.upgrades). See docs/design/levelling.md.

## The numbers each group scales (on top of GrowthRules' stage scaling).
const FIELDS := {
	&"health": [&"max_health", &"health_regen"],
	&"stamina": [&"max_stamina", &"stamina_regen", &"glide_stamina_regen"],
	&"dig": [&"dig_rate"],
	&"strength": [&"bite_damage", &"claw_damage"],
	&"hunger": [&"food_drain", &"water_drain"],
	&"climb": [&"flap_climb"],
	&"senses": [&"hunt_seconds", &"hunt_range", &"target_range"],
	&"zoom": [&"zoom_drag"],
	&"tail": [&"tail_damage", &"tail_knock"],
	&"sweep": [&"tail_reach"],
	&"gust": [&"gust_knock", &"gust_down"],
	&"tempest": [&"gust_reach"],
	&"night": [&"night_seconds"],
}
## No group's first-tier sum goes below this ratio, whatever the content
## says (later tiers still lower it, toward 0).
const MIN_FACTOR := 0.1


## Every upgrade in content, sorted by id.
static func all() -> Array[UpgradeDef]:
	var out: Array[UpgradeDef] = []
	for u: Variant in ContentRegistry.all("upgrades"):
		out.append(u)
	return out


static func by_id(id: StringName) -> UpgradeDef:
	return ContentRegistry.get_def("upgrades", id) as UpgradeDef


## The most ranks `u` can be bought to: `max_rank` (one tier) times the
## levelling's `upgrade_tiers`.
static func rank_cap(u: UpgradeDef, d: LevellingDef = LevelRules.def()) -> int:
	return maxi(u.max_rank, 1) * maxi(d.upgrade_tiers, 1)


## How many first-tier ranks `rank` ranks of `u` are worth: a rank of
## tier t counts 1 / (1 + tier_falloff × t) (ranks over the cap do not
## count). Grows without end, more slowly each tier.
static func weight(u: UpgradeDef, rank: int, d: LevellingDef = LevelRules.def()) -> float:
	var left := clampi(rank, 0, rank_cap(u, d))
	var per := maxi(u.max_rank, 1)
	var total := 0.0
	var tier := 0
	while left > 0:
		var n := mini(left, per)
		total += float(n) / (1.0 + maxf(d.tier_falloff, 0.0) * tier)
		left -= n
		tier += 1
	return total


## The tier (0 = the first) each of `u`'s `max_rank` pips shows at `rank`,
## -1 for an unlit pip: the pips of the tier being filled light one by one
## over the full colour of the tier before (rank 6 of 5: one pip of tier 1,
## four of tier 0).
static func pips(u: UpgradeDef, rank: int, d: LevellingDef = LevelRules.def()) -> Array[int]:
	var per := maxi(u.max_rank, 1)
	var r := clampi(rank, 0, rank_cap(u, d))
	var full := r / per
	var part := r % per
	var out: Array[int] = []
	for i in per:
		if i < part:
			out.append(full)
		else:
			out.append(full - 1)
	return out


## Group -> ratio for `ranks` (1 for a group nothing changes). Ranks of the
## same group add up: two ranks of +10 % are +20 %; ranks past the first
## tier count less (`weight`). A lowering group (hunger, zoom) adds up in
## the first tier, then divides: × 1 / (1 + |per rank| × the rest's
## weight), so it keeps falling and never reaches 0.
static func factors(ranks: Dictionary, list: Array[UpgradeDef] = all()) -> Dictionary:
	var out := {}
	var shrink := {}
	for g in UpgradeDef.GROUPS:
		out[g] = 1.0
		shrink[g] = 1.0
	for u in list:
		var rank := int(ranks.get(String(u.id), 0))
		if rank <= 0:
			continue
		var w := weight(u, rank)
		var first := float(mini(rank, maxi(u.max_rank, 1)))
		for g in UpgradeDef.GROUPS:
			var p := u.per_rank(g)
			if p >= 0.0:
				out[g] += p * w
			else:
				out[g] += p * first
				shrink[g] /= 1.0 + absf(p) * (w - first)
	for g in UpgradeDef.GROUPS:
		out[g] = maxf(out[g], MIN_FACTOR) * shrink[g]
	return out


## `grown` (a dragon's numbers for its stage, GrowthRules.grown_def) with
## the ranks applied: a copy, or `grown` itself when nothing changes.
static func apply(grown: DragonDef, ranks: Dictionary, list: Array[UpgradeDef] = all()) -> DragonDef:
	if ranks.is_empty():
		return grown
	var f := factors(ranks, list)
	var d := grown.duplicate() as DragonDef
	for g: StringName in FIELDS:
		for field: StringName in FIELDS[g]:
			d.set(field, float(d.get(field)) * f[g])
	var size: float = f[&"size"]
	if not is_equal_approx(size, 1.0):
		for field: StringName in GrowthRules.LENGTHS + GrowthRules.HEAD:
			d.set(field, float(d.get(field)) * size)
		d.model_scale *= size
	return d


## The grown ability with the ranks applied (damage and effect), or null.
static func apply_ability(grown: AbilityDef, ranks: Dictionary, list: Array[UpgradeDef] = all()) -> AbilityDef:
	if grown == null or ranks.is_empty():
		return grown
	var ratio: float = factors(ranks, list)[&"ability"]
	if is_equal_approx(ratio, 1.0):
		return grown
	var a := grown.duplicate() as AbilityDef
	a.damage *= ratio
	a.damage_per_second *= ratio
	a.effect_strength *= ratio
	return a


## Points spent on `ranks`.
static func spent(ranks: Dictionary, list: Array[UpgradeDef] = all()) -> int:
	var total := 0
	for u in list:
		total += maxi(int(ranks.get(String(u.id), 0)), 0) * u.cost
	return total


## Points earned with `xp` and not yet spent (never below 0).
static func points_left(xp: float, ranks: Dictionary, list: Array[UpgradeDef] = all()) -> int:
	return maxi(LevelRules.points(xp) - spent(ranks, list), 0)


## Why the next rank of `u` cannot be bought ("" = it can). `has_ability`:
## the dragon has an ability its upgrade could change.
static func refusal(u: UpgradeDef, xp: float, ranks: Dictionary, has_ability: bool, list: Array[UpgradeDef] = all()) -> String:
	var why := blocked(u, xp, ranks, has_ability)
	if why != "":
		return why
	var left := points_left(xp, ranks, list)
	if left < u.cost:
		return "%s costs %d point%s, you have %d" % [u.display_name, u.cost, "" if u.cost == 1 else "s", left]
	return ""


## Why the next rank of `u` cannot be bought whatever the points ("" =
## only points can stand in its way): last rank, level, no ability.
static func blocked(u: UpgradeDef, xp: float, ranks: Dictionary, has_ability: bool) -> String:
	if u == null:
		return "No such upgrade"
	if int(ranks.get(String(u.id), 0)) >= rank_cap(u):
		return "%s is at its last rank" % u.display_name
	if LevelRules.level_for(xp) < u.min_level:
		return "%s needs level %d" % [u.display_name, u.min_level]
	if u.ability != 0.0 and not has_ability:
		return "%s needs an ability (yours has none)" % u.display_name
	return ""


## `ranks` with one more rank of `u` (a copy; the caller checked `refusal`).
static func bought(u: UpgradeDef, ranks: Dictionary) -> Dictionary:
	var out := ranks.duplicate()
	out[String(u.id)] = int(ranks.get(String(u.id), 0)) + 1
	return out


## The group `u` changes (its first non-zero one; `size` rides along with
## another), or &"" for none.
static func group_of(u: UpgradeDef) -> StringName:
	for g in UpgradeDef.GROUPS:
		if u.per_rank(g) != 0.0:
			return g
	return &""


## Name and number shown for a group's effect on a dragon with `d` and
## `ability` (the upgrade screen's "now -> next").
static func shown(group: StringName, d: DragonDef, ability: AbilityDef) -> Array:
	match group:
		&"health": return ["Health", d.max_health]
		&"stamina": return ["Stamina", d.max_stamina]
		&"dig": return ["Bites a second", d.dig_rate]
		&"strength": return ["Bite damage", d.bite_damage]
		&"hunger": return ["Food a minute", d.food_drain * 60.0]
		&"climb": return ["Climb speed (m/s)", d.flap_climb]
		&"senses": return ["Hunt sense reach (m)", d.hunt_range]
		&"zoom": return ["Zoom climb drag (%)", d.zoom_drag * 100.0]
		&"tail": return ["Tail sweep damage", d.tail_damage]
		&"sweep": return ["Tail sweep reach (m)", d.tail_reach]
		&"gust": return ["Wing gust push (m/s)", d.gust_knock]
		&"tempest": return ["Wing gust reach (m)", d.gust_reach]
		&"night": return ["Night vision time (s)", d.night_seconds]
		&"ability":
			if ability == null:
				return ["Ability", 0.0]
			if ability.damage_per_second > 0.0:
				return ["Ability damage a second", ability.damage_per_second]
			if ability.damage > 0.0:
				return ["Ability damage", ability.damage]
			return ["Ability effect", ability.effect_strength]
	return ["", 0.0]


## [name, now, next] of what one more rank of `u` changes for a dragon of
## `species` at `stage` with `ranks` (next = now at the last rank).
static func preview(u: UpgradeDef, species: DragonDef, stage: GrowthStageDef, ranks: Dictionary, list: Array[UpgradeDef] = all()) -> Array:
	var group := group_of(u)
	var grown := GrowthRules.grown_def(species, stage)
	var base := AbilityDef.load_by_id(species.ability) if species.ability != &"" else null
	var grown_ability := GrowthRules.grown_ability(base, stage)
	var now: Array = shown(group, apply(grown, ranks, list), apply_ability(grown_ability, ranks, list))
	var after := ranks if int(ranks.get(String(u.id), 0)) >= rank_cap(u) else bought(u, ranks)
	var next: Array = shown(group, apply(grown, after, list), apply_ability(grown_ability, after, list))
	return [now[0], now[1], next[1]]

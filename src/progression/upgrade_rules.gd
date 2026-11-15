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
}
## No group goes below this ratio, whatever the content says.
const MIN_FACTOR := 0.1


## Every upgrade in content, sorted by id.
static func all() -> Array[UpgradeDef]:
	var out: Array[UpgradeDef] = []
	for u: Variant in ContentRegistry.all("upgrades"):
		out.append(u)
	return out


static func by_id(id: StringName) -> UpgradeDef:
	return ContentRegistry.get_def("upgrades", id) as UpgradeDef


## Group -> ratio for `ranks` (1 for a group nothing changes). Ranks of the
## same group add up: two ranks of +10 % are +20 %.
static func factors(ranks: Dictionary, list: Array[UpgradeDef] = all()) -> Dictionary:
	var out := {}
	for g in UpgradeDef.GROUPS:
		out[g] = 1.0
	for u in list:
		var rank := mini(int(ranks.get(String(u.id), 0)), u.max_rank)
		if rank <= 0:
			continue
		for g in UpgradeDef.GROUPS:
			out[g] += u.per_rank(g) * rank
	for g in UpgradeDef.GROUPS:
		out[g] = maxf(out[g], MIN_FACTOR)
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
	if u == null:
		return "No such upgrade"
	var rank := int(ranks.get(String(u.id), 0))
	if rank >= u.max_rank:
		return "%s is at its last rank" % u.display_name
	if LevelRules.level_for(xp) < u.min_level:
		return "%s needs level %d" % [u.display_name, u.min_level]
	if u.ability != 0.0 and not has_ability:
		return "%s needs an ability (yours has none)" % u.display_name
	var left := points_left(xp, ranks, list)
	if left < u.cost:
		return "%s costs %d point%s, you have %d" % [u.display_name, u.cost, "" if u.cost == 1 else "s", left]
	return ""


## `ranks` with one more rank of `u` (a copy; the caller checked `refusal`).
static func bought(u: UpgradeDef, ranks: Dictionary) -> Dictionary:
	var out := ranks.duplicate()
	out[String(u.id)] = int(ranks.get(String(u.id), 0)) + 1
	return out

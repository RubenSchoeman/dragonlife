class_name LevelRules
extends RefCounted
## Levelling: XP each level needs, the level of an amount of XP, and how
## much XP each source gives. Plain rules (no scene tree); the numbers come
## from a LevellingDef (content, or a code default). See
## docs/design/levelling.md.

static var _cached: LevellingDef


## The levelling numbers in content (`levelling/default`), or the defaults.
static func def() -> LevellingDef:
	if _cached == null:
		_cached = ContentRegistry.get_def("levelling", &"default") as LevellingDef
		if _cached == null:
			_cached = LevellingDef.new()
	return _cached


## Total XP needed for `level` (level 1 needs none).
static func xp_for_level(level: int, d: LevellingDef = def()) -> float:
	if level <= 1:
		return 0.0
	return d.level_base * pow(float(level - 1), d.level_power)


## The level reached with `xp` (1 .. max_level).
static func level_for(xp: float, d: LevellingDef = def()) -> int:
	var level := 1
	while level < d.max_level and xp >= xp_for_level(level + 1, d) - 0.0001:
		level += 1
	return level


## Share (0..1) of the way from this level to the next (1 at the last level).
static func progress(xp: float, d: LevellingDef = def()) -> float:
	var level := level_for(xp, d)
	if level >= d.max_level:
		return 1.0
	var from := xp_for_level(level, d)
	var to := xp_for_level(level + 1, d)
	return clampf((xp - from) / maxf(to - from, 0.001), 0.0, 1.0)


## Upgrade points earned with `xp` (spent ones not taken off).
static func points(xp: float, d: LevellingDef = def()) -> int:
	return (level_for(xp, d) - 1) * d.points_per_level


## XP for `food` points that went into the food bar.
static func food_xp(food: float, d: LevellingDef = def()) -> float:
	return maxf(food, 0.0) * d.xp_per_food


## XP for killing an animal of `mass` kg (at most `xp_max_kill`).
static func kill_xp(mass: float, d: LevellingDef = def()) -> float:
	return maxf(minf(mass * d.xp_per_kg, d.xp_max_kill), d.xp_min_kill)


## XP for killing an animal of `mass` kg, `hunted` = marked by the
## killer's hunt sense.
static func hunt_kill_xp(mass: float, hunted: bool, d: LevellingDef = def()) -> float:
	return kill_xp(mass, d) * (d.hunt_xp_factor if hunted else 1.0)


## XP for killing a creature of kind `fauna` (an animal or a human; humans
## give `xp_human_factor` × their own `xp_factor` times an animal's of the
## same mass), `hunted` =
## marked by the killer's hunt sense.
static func creature_kill_xp(fauna: FaunaDef, hunted: bool, d: LevellingDef = def()) -> float:
	if fauna is SiegeDef:
		return maxf((fauna as SiegeDef).kill_xp, 0.0)
	var xp := hunt_kill_xp(fauna.mass, hunted, d)
	if fauna is HumanDef:
		xp *= maxf(d.xp_human_factor, 0.0) * maxf((fauna as HumanDef).xp_factor, 0.0)
	return xp


## XP for killing a dragon of stage size `size`.
static func dragon_kill_xp(size: float, d: LevellingDef = def()) -> float:
	return d.xp_dragon_kill * maxf(size, 0.0)


## XP for killing a human player whose body looks like `look` (a castle
## human's kind): as for killing one of those (`creature_kill_xp`).
static func human_player_kill_xp(look: HumanDef, d: LevellingDef = def()) -> float:
	if look == null:
		return maxf(d.xp_min_kill, 0.0)
	return creature_kill_xp(look, false, d)


## Whole days crossed going from age `old_age` to `new_age` (0 when it got
## younger or stayed within one day).
static func days_crossed(old_age: float, new_age: float) -> int:
	return maxi(floori(new_age) - floori(old_age), 0)


## XP for growing into a new stage.
static func stage_xp(d: LevellingDef = def()) -> float:
	return maxf(d.xp_stage, 0.0)


## Growth stages entered going from age `old_age` to `new_age` (days).
static func stages_crossed(old_age: float, new_age: float, list: Array[GrowthStageDef] = GrowthRules.stages()) -> int:
	var n := 0
	for s in list:
		if s.from_day > old_age and s.from_day <= new_age:
			n += 1
	return n


## XP for `days` whole days of age.
static func days_xp(days: int, d: LevellingDef = def()) -> float:
	return maxf(float(days), 0.0) * d.xp_per_day


## XP a dragon living on as its young starts with.
static func heir_xp(parent_xp: float, d: LevellingDef = def()) -> float:
	return maxf(parent_xp, 0.0) * clampf(d.heir_share, 0.0, 1.0)

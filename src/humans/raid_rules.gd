class_name RaidRules
extends RefCounted
## Who raids which nest, when, and with how many: castles near a built nest
## send raids every few in-game days, bigger at a higher level, until they
## are cleared. Plain static rules (no scene tree). See docs/design/raids.md.

## The farthest any style raids (m): CastleDef.raid_range is at most this,
## so services look for raiders within it.
const SEARCH := 2000.0
## Mixed into the gap hash (raids only).
const SALT := 0x7a1d5
## Raiders go for targets within this distance (m, flat) of the nest.
const AREA := 60.0
## A raider this close (m, flat) to the nest's middle has got there.
const AT_NEST := 4.0
## Target ranks: lower goes first (eggs and young, then the mate, then the
## nest's players).
const RANK_YOUNG := 0
const RANK_MATE := 1
const RANK_PLAYER := 2


## Whether the nest at `nest_pos` is within the castle's raid range (flat).
static func in_range(site: CastleSite, nest_pos: Vector3) -> bool:
	return site != null and site.def != null \
			and CastleSites.flat(site.centre, nest_pos) <= site.def.raid_range


## Whether a castle raids the nest at `nest_pos`: in range, held (not
## cleared, a human left; a style without humans never raids) and raids on
## in the world (`ratio` = WorldSettings.raids over 0).
static func eligible(site: CastleSite, garrison: CastleGarrison, nest_pos: Vector3, ratio: float) -> bool:
	if ratio <= 0.0 or garrison == null or not in_range(site, nest_pos):
		return false
	return garrison.has_humans() and not garrison.is_cleared() and garrison.humans_left() > 0


## The castle that raids the nest at `nest_pos`: the nearest eligible one of
## `sites`, or null. `garrisons` maps site id -> CastleGarrison; a site
## without an entry has its full garrison.
static func raider(nest_pos: Vector3, sites: Array[CastleSite], garrisons: Dictionary, ratio: float) -> CastleSite:
	var best: CastleSite = null
	var best_d := INF
	for site in sites:
		if site == null or site.def == null:
			continue
		var g: CastleGarrison = garrisons.get(site.id)
		if g == null:
			g = CastleGarrison.of(site)
		if not eligible(site, g, nest_pos, ratio):
			continue
		var d := CastleSites.flat(site.centre, nest_pos)
		if d < best_d or (d == best_d and String(site.id) < String(best.id)):
			best = site
			best_d = d
	return best


## In-game days from raid `count` (0 = the first) to the next, between the
## style's raid_days_min and raid_days_max, drawn from the world seed, the
## castle and the nest (the same world plays out the same).
static func gap_days(world_seed: int, castle_id: StringName, nest_id: int, count: int, def: CastleDef) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world_seed, String(castle_id), nest_id, count, SALT])
	var low := maxf(def.raid_days_min, 0.0)
	return lerpf(low, maxf(def.raid_days_max, low), rng.randf())


## The clock time (WorldClock.seconds) of the next raid: `from` (the last
## raid, or when the castle first found the nest) plus the gap.
static func next_time(from: float, world_seed: int, castle_id: StringName, nest_id: int, count: int,
		def: CastleDef, day_length: float) -> float:
	return from + gap_days(world_seed, castle_id, nest_id, count, def) * day_length


## Raiders the castle would like to send at the owner's `level` (before what
## it can spare): (raid_base + raid_per_level x level) x ratio, rounded, at
## least 1 while ratio is over 0.
static func wanted(level: int, ratio: float, def: CastleDef) -> int:
	if ratio <= 0.0:
		return 0
	return maxi(roundi((def.raid_base + def.raid_per_level * maxi(level, 0)) * ratio), 1)


## Humans the castle can spare: those left minus a home guard of
## floor(left x raid_keep), at least one while any is left.
static func spare(garrison: CastleGarrison, def: CastleDef) -> int:
	var left := garrison.humans_left()
	if left <= 0:
		return 0
	return maxi(left - floori(left * clampf(def.raid_keep, 0.0, 1.0)), 1)


## The raid party's size: what it wants, capped by what it can spare (0 when
## it cannot raid).
static func group_size(level: int, ratio: float, garrison: CastleGarrison, def: CastleDef) -> int:
	if garrison == null or garrison.is_cleared():
		return 0
	return mini(wanted(level, ratio, def), spare(garrison, def))


## The level a raid is sized by: the highest of the nest's players' levels
## (a pair's nest: the higher of the two), at least 1.
static func level_of(levels: Array[int]) -> int:
	var best := 1
	for l in levels:
		best = maxi(best, l)
	return best


## The roles a party of `size` is made of: in `order` (CastleGarrison.roles():
## footmen, archers, riders, knights last), as many of each as `available`
## (role -> humans of it free to go) gives, until it is `size`. Catapults
## and horses never go.
static func party_roles(order: Array[StringName], available: Dictionary, size: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for role in order:
		if role == CastleGarrison.CATAPULT or role == CastleGarrison.HORSE:
			continue
		for i in int(available.get(role, 0)):
			if out.size() >= size:
				return out
			out.append(role)
	return out


## Whether a raid party turns for home, and why ("" = not yet): half of it
## dead, or it struck down as many eggs and young as it numbered, or it got
## to the nest and nothing is left there to attack, or its time is up
## (`at_nest`: clock seconds since the first got there, INF before;
## `out`: since it set off).
static func turn_home(size: int, dead: int, struck: int, at_nest: float, out: float, targets_left: bool,
		def: CastleDef, day_length: float) -> String:
	if size <= 0 or dead * 2 >= size:
		return "half the party is dead"
	if struck >= size:
		return "each struck down an egg or young"
	if at_nest != INF and not targets_left:
		return "nothing left to attack"
	var stay := raid_seconds(def, day_length)
	if (at_nest != INF and at_nest >= stay) or out >= stay * 2.0:
		return "its time is up"
	return ""


## Clock seconds a party stays at the nest (CastleDef.raid_time).
static func raid_seconds(def: CastleDef, day_length: float) -> float:
	return maxf(def.raid_time, 0.0) / 24.0 * day_length


## Clock seconds before a raid that its warning (the war horn) comes.
static func warning_seconds(def: CastleDef, day_length: float) -> float:
	return maxf(def.raid_warning, 0.0) / 24.0 * day_length


## The compass word for the way from `from` to `to` (flat; north is -Z,
## east +X): "north", "north-east", ... "" when they are on one spot.
static func compass(from: Vector3, to: Vector3) -> String:
	var d := Vector2(to.x - from.x, to.z - from.z)
	if d.length_squared() < 0.0001:
		return ""
	# Degrees clockwise from north.
	var bearing := fposmod(rad_to_deg(atan2(d.x, -d.y)), 360.0)
	const NAMES := ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]
	return NAMES[int(round(bearing / 45.0)) % 8]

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


# --- Off-screen raids (docs/design/raids.md, "Off-screen raids") -------------

## The mate fights at home: its strength counts this many times. 4: a full
## fire mate (1792 alone) holds off 3 or 4 footmen (levels 1-5: 3375, 6000)
## and loses to 5 (level 6 on: 9375), when the fort is the player's to clear.
const HOME_EDGE := 4.0
## A nest up an ancient tree: the mate's edge counts this many times more
## (the raiders come up the trunk a few at a time; docs/design/ancient_trees.md).
const TREE_EDGE := 2.0
## A beaten party loses each raider with this chance (they run when half
## are down), at least one.
const LOSER_DEATH := 0.5
## A beaten mate loses this share of its health, but keeps at least
## MATE_FLOOR of its full health (it is driven off, not killed).
const MATE_HURT := 0.5
const MATE_FLOOR := 0.1
## Mixed into the settle hash.
const SETTLE_SALT := 0x5e771e


## One human's fighting power: x = health counting its armour (max_health /
## (1 - armour)), y = damage per second of its hand weapon.
static func human_power(def: HumanDef) -> Vector2:
	if def == null:
		return Vector2.ZERO
	return Vector2(def.max_health / maxf(1.0 - def.armour, 0.1), def.bite_damage / maxf(def.attack_interval, 0.1))


## A party's power: the sums of its humans' (`roles`: HumanDef ids).
static func party_power(roles: Array[StringName]) -> Vector2:
	var p := Vector2.ZERO
	for role in roles:
		p += human_power(HumanDef.by_id(role))
	return p


## The mate's power: x = its health now, y = its species' bite and claw in
## turn, one strike every StrikeTurn.PAUSE (zero without a mate).
static func mate_power(def: DragonDef, health: float) -> Vector2:
	if def == null or health <= 0.0:
		return Vector2.ZERO
	return Vector2(health, (def.bite_damage + def.claw_damage) * 0.5 / StrikeTurn.PAUSE)


## A side's strength: health x damage per second (the square law: twice the
## men are four times as strong).
static func strength(power: Vector2) -> float:
	return power.x * power.y


## The fight at a nest nobody is near: a party of `size` (power `raid`)
## against the mate (power `mate`, full health `mate_max`; zero = no mate).
## The stronger wins (the mate with HOME_EDGE; a tie is the mate's). The
## winner loses 1 - sqrt(1 - weaker / stronger) of itself; a beaten party
## loses each raider with LOSER_DEATH (at least one), a beaten mate
## MATE_HURT of its health (down to MATE_FLOOR of full). Raider deaths are
## drawn from `rng_seed`. Returns {"raiders_win": bool, "lost": Array[int]
## (indices into the party), "mate_loss": float (health)}.
## `in_tree`: the nest is up an ancient tree (TREE_EDGE).
static func settle(size: int, raid: Vector2, mate: Vector2, mate_max: float, rng_seed: int, in_tree: bool = false) -> Dictionary:
	var out := {"raiders_win": false, "lost": [] as Array[int], "mate_loss": 0.0}
	if size <= 0:
		return out
	var r_s := strength(raid)
	var m_s := strength(mate) * HOME_EDGE * (TREE_EDGE if in_tree else 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([rng_seed, SETTLE_SALT])
	var death := LOSER_DEATH
	if r_s > m_s:
		out["raiders_win"] = true
		death = 1.0 - sqrt(1.0 - m_s / r_s)
		if mate.x > 0.0:
			out["mate_loss"] = clampf(mate.x * MATE_HURT, 0.0, maxf(mate.x - mate_max * MATE_FLOOR, 0.0))
	else:
		out["mate_loss"] = mate.x * (1.0 - sqrt(maxf(1.0 - r_s / maxf(m_s, 0.001), 0.0)))
	var lost: Array[int] = []
	for i in size:
		if rng.randf() < death:
			lost.append(i)
	if not out["raiders_win"] and lost.is_empty():
		lost.append(rng.randi_range(0, size - 1))
	out["lost"] = lost
	return out


## The record raiders take from a nest that lost a fight: the youngest
## (eggs first, as they are youngest), by `age`, the one laid last of a
## tie; -1 when there is none.
## `young`: BuiltNest.young.
static func victim(young: Array[Dictionary]) -> int:
	var best := -1
	for i in young.size():
		if best < 0:
			best = i
			continue
		var a := float(young[i].get("age", 0.0))
		var b := float(young[best].get("age", 0.0))
		if a < b or (a == b and int(young[i].get("id", 0)) > int(young[best].get("id", 0))):
			best = i
	return best


## What the nest's players are told about a raid they were away for.
## `castle`: "fort"; `lost`: "egg", "hatchling", "young one" or "" (none);
## `mate`: "" (no mate), "hurt", "won", "won hurt"; raiders fallen of size.
static func away_text(castle: String, raiders_win: bool, lost: String, mate: String, fallen: int, size: int) -> String:
	var head := "Raiders from the %s came to your nest while you were away" % castle
	var parts := PackedStringArray()
	if not raiders_win:
		parts.append("your mate drove them off" + (" but was hurt" if mate == "won hurt" else ""))
	else:
		if lost != "":
			parts.append(("an egg was lost" if lost == "egg" else "your %s was killed" % lost))
		if mate == "hurt":
			parts.append("your mate was hurt")
		if parts.is_empty():
			return head + " and found nothing to take."
	var tail := "" if fallen <= 0 else " (%d of %d raiders fell)" % [fallen, size]
	return head + ": " + ", ".join(parts) + tail + "."

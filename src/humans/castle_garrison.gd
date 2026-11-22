class_name CastleGarrison
extends RefCounted
## Who holds one castle: how many humans of each role are left, against the
## style's full garrison (CastleDef.garrison). Live humans are counted here
## too (they are part of `left`); a death lowers the count at once, folding
## live humans back into counts changes nothing. Plain class.
## See docs/design/humans.md, "Garrison".

## The castle's site id.
var id := &""
## Siege engines are counted as a role too...
const CATAPULT := &"catapult"
## ...and the stable's tame horses (they do not count toward the castle's
## losses: a dead horse breaks no one's morale, and a castle whose people
## are all dead is cleared, horses or not).
const HORSE := &"horse"

## role -> count at full strength (from the CastleDef; its `catapults` as
## the role `catapult`).
var full := {}
## role -> count left (live or not).
var left := {}
## Goes up with every change (castle state sync).
var version := 0
## A ruin for good: every human of it died and no farm of it has a farmer
## left (no regrowth, no recruits; its stable's horses ran off wild). Set
## by GarrisonService (`check_cleared`) or `empty`, saved; only `fill`
## (console) takes it back. With farmers left it is only empty
## (`is_empty`): its farms send recruits (Phase 28).
var cleared := false
## Regrowth progress toward the next human (0..1; saved as "regrow"). A
## castle short of people gains `groups()` humans per in-game day.
var regrow := 0.0
## Recruits from its farms: progress toward the next one (0..1; saved as
## "levy"). Each farm with FarmWork.KEEP farmers sends one an in-game day
## while it is short (Phase 28).
var levy := 0.0

## A surviving group: this many humans (any roles) left.
const GROUP := 4


static func of(site: CastleSite) -> CastleGarrison:
	var g := CastleGarrison.new()
	g.id = site.id
	if site.def != null:
		for role: Variant in site.def.garrison:
			g.full[StringName(str(role))] = maxi(int(site.def.garrison[role]), 0)
		if site.def.catapults > 0:
			g.full[CATAPULT] = site.def.catapults
		if site.def.stable > 0:
			g.full[HORSE] = site.def.stable
	g.fill()
	return g


func count(role: StringName) -> int:
	return int(left.get(role, 0))


func total() -> int:
	var n := 0
	for role: StringName in left:
		n += int(left[role])
	return n


func full_total() -> int:
	var n := 0
	for role: StringName in full:
		n += int(full[role])
	return n


## Share of the garrison (not its horses) that has died (0 full .. 1
## cleared).
func lost() -> float:
	var f := full_total() - int(full.get(HORSE, 0))
	return 0.0 if f <= 0 else 1.0 - float(total() - count(HORSE)) / float(f)


## Humans left (not siege engines, not horses; live or not).
func humans_left() -> int:
	return total() - count(HORSE) - count(CATAPULT)


## Whether the style has humans at all (a castle without can never be
## cleared).
func has_humans() -> bool:
	return full_total() - int(full.get(HORSE, 0)) - int(full.get(CATAPULT, 0)) > 0


## A ruin for good (see `cleared`).
func is_cleared() -> bool:
	return cleared


## No human left to hold it (a catapult without crew holds nothing), but
## not a ruin: its farms may send new ones.
func is_empty() -> bool:
	return not cleared and has_humans() and humans_left() <= 0


## Held: not cleared and not empty (it raids, sallies and regrows).
func is_held() -> bool:
	return not cleared and not is_empty()


## "cleared", "empty" or "held".
func state_name() -> String:
	return "cleared" if cleared else ("empty" if is_empty() else "held")


## Marks it cleared when its last human is gone and no farm of it has a
## farmer (`farms_held`). True only at the moment it happens (once for
## good).
func check_cleared(farms_held: bool = false) -> bool:
	if cleared or not has_humans() or humans_left() > 0 or farms_held:
		return false
	cleared = true
	levy = 0.0
	version += 1
	return true


## A human of `role` died.
func died(role: StringName) -> void:
	if left.has(role) and int(left[role]) > 0:
		left[role] = int(left[role]) - 1
		version += 1


## Back to full strength (and held again).
func fill() -> void:
	left = full.duplicate()
	cleared = false
	regrow = 0.0
	levy = 0.0
	version += 1


## Nobody left: cleared.
func empty() -> void:
	for role: StringName in full:
		left[role] = 0
	cleared = has_humans()
	regrow = 0.0
	levy = 0.0
	version += 1


## Surviving groups of GROUP humans (a part group counts): humans
## regrown per in-game day.
func groups() -> int:
	return ceili(float(humans_left()) / float(GROUP))


## The first role short of its full count in regrowth order (humans by
## `roles()`, knights last; then the stable's horses; never catapults:
## regrowth refills people, not engines), or &"" when nothing is short.
func next_regrow() -> StringName:
	for role in roles():
		if role != CATAPULT and count(role) < int(full.get(role, 0)):
			return role
	return &""


## Whether it regrows: held (not cleared, someone left) and short of
## someone.
func regrowing() -> bool:
	return not is_cleared() and humans_left() > 0 and next_regrow() != &""


## One regrowth step: the next role short gets one back; a mounted man
## brings a horse when the stable is short. Returns the roles added.
func regrow_one() -> Array[StringName]:
	var out: Array[StringName] = []
	var role := next_regrow()
	if role == &"":
		return out
	left[role] = count(role) + 1
	out.append(role)
	var h := HumanDef.by_id(role)
	if h != null and h.mounted and count(HORSE) < int(full.get(HORSE, 0)):
		left[HORSE] = count(HORSE) + 1
		out.append(HORSE)
	version += 1
	return out


## `days` of in-game time pass: while it regrows, `groups()` humans a day
## (counted again after each one). Returns the roles added, in order.
func grow(days: float) -> Array[StringName]:
	var out: Array[StringName] = []
	while days > 0.0 and regrowing():
		var rate := float(groups())
		var need := (1.0 - regrow) / rate
		if days < need:
			regrow += days * rate
			return out
		days -= need
		regrow = 0.0
		out.append_array(regrow_one())
	if not regrowing():
		regrow = 0.0
	return out


## The role the next recruit from its farms takes (`pending`: role ->
## recruits already on their way, counted as there), or &"" when nothing
## is short or it is cleared: the first short human role in `roles()`
## order (never catapults or horses), mounted roles only once it has a
## GROUP of humans again (counting those on their way).
func next_levy(pending: Dictionary = {}) -> StringName:
	if cleared or not has_humans():
		return &""
	var have := humans_left()
	for role: StringName in pending:
		have += int(pending[role])
	for role in roles():
		if role == CATAPULT or role == HORSE:
			continue
		var h := HumanDef.by_id(role)
		if h == null:
			continue
		if h.mounted and have < GROUP:
			continue
		if count(role) + int(pending.get(role, 0)) < int(full.get(role, 0)):
			return role
	return &""


## `days` pass with `farms` farms sending recruits: how many recruits are
## due now (levy progress kept below 1; none while nothing is short, then
## the progress goes back to 0). The caller sends each (`join` when it
## arrives or at once).
func levy_due(days: float, farms: int, pending: Dictionary = {}) -> int:
	if next_levy(pending) == &"":
		levy = 0.0
		return 0
	if farms <= 0 or days <= 0.0:
		return 0
	levy += days * float(farms)
	var n := floori(levy)
	levy -= float(n)
	return n


## A recruit of `role` arrives (or is counted at once): one more of it, and
## a horse for a mounted man while the stable is short. False when the
## role is full already.
func join(role: StringName) -> bool:
	if count(role) >= int(full.get(role, 0)):
		return false
	left[role] = count(role) + 1
	var h := HumanDef.by_id(role)
	if h != null and h.mounted and count(HORSE) < int(full.get(HORSE, 0)):
		left[HORSE] = count(HORSE) + 1
	version += 1
	return true


## Whether it differs from a full garrison (only those are saved, task 4).
func differs() -> bool:
	if cleared:
		return true
	for role: StringName in full:
		if count(role) != int(full[role]):
			return true
	return false


## The save record (castles.json): {"garrison": {role: count}}, and
## "cleared": true once cleared.
func to_save() -> Dictionary:
	var g := {}
	for role: StringName in full:
		g[String(role)] = count(role)
	var out := {"garrison": g}
	if cleared:
		out["cleared"] = true
	else:
		if regrow > 0.0:
			out["regrow"] = snappedf(regrow, 0.0001)
		if levy > 0.0:
			out["levy"] = snappedf(levy, 0.0001)
	return out


## Takes the counts from a save record: roles the style no longer has are
## dropped, counts kept within 0..full. A cleared castle has no human (nor
## horse) left, whatever the counts say (a role added to the style later
## does not bring it back).
func from_save(record: Dictionary) -> void:
	var g: Variant = record.get("garrison", {})
	if g is Dictionary:
		for role: Variant in g:
			var r := StringName(str(role))
			if full.has(r):
				left[r] = clampi(int(g[role]), 0, int(full[r]))
	regrow = clampf(float(record.get("regrow", 0.0)), 0.0, 0.9999)
	levy = clampf(float(record.get("levy", 0.0)), 0.0, 0.9999)
	if record.get("cleared", false) == true and has_humans():
		cleared = true
		regrow = 0.0
		levy = 0.0
		for role: StringName in full:
			if role != CATAPULT:
				left[role] = 0
	version += 1


## The roles in spawn (and regrowth) order with their counts left:
## catapults first (their crews are footmen), then the humans by
## `HumanDef.regrow_rank` (knights last), footmen first within a rank, then
## by name; horses last (short of room, the people come first).
func roles() -> Array[StringName]:
	var out: Array[StringName] = []
	var rank := {}
	for role: StringName in left:
		out.append(role)
		var h := HumanDef.by_id(role)
		rank[role] = h.regrow_rank if h != null else 0
	out.sort_custom(func(a: StringName, b: StringName) -> bool:
		if (a == CATAPULT) != (b == CATAPULT):
			return a == CATAPULT
		if (a == HORSE) != (b == HORSE):
			return b == HORSE
		if int(rank[a]) != int(rank[b]):
			return int(rank[a]) < int(rank[b])
		if (a == &"footman") != (b == &"footman"):
			return a == &"footman"
		return String(a) < String(b))
	return out


func describe() -> String:
	var parts := PackedStringArray()
	for role in roles():
		parts.append("%s %d/%d" % [role, count(role), int(full.get(role, 0))])
	return ", ".join(parts) if not parts.is_empty() else "no garrison"

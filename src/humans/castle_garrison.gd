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
## Every human of it died: a ruin for good (no regrowth; its stable's
## horses ran off wild). Set by GarrisonService when the last one dies (or
## by `empty`), saved; only `fill` (console) takes it back.
var cleared := false
## Regrowth progress toward the next human (0..1; saved as "regrow"). A
## castle short of people gains `groups()` humans per in-game day.
var regrow := 0.0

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


## Cleared, or no human left to hold it (a catapult without crew holds
## nothing).
func is_cleared() -> bool:
	return cleared or (has_humans() and humans_left() <= 0)


## Marks it cleared when its last human is gone. True only at the moment it
## happens (once for good).
func check_cleared() -> bool:
	if cleared or not has_humans() or humans_left() > 0:
		return false
	cleared = true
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
	version += 1


## Nobody left: cleared.
func empty() -> void:
	for role: StringName in full:
		left[role] = 0
	cleared = has_humans()
	regrow = 0.0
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
	elif regrow > 0.0:
		out["regrow"] = snappedf(regrow, 0.0001)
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
	if record.get("cleared", false) == true and has_humans():
		cleared = true
		regrow = 0.0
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

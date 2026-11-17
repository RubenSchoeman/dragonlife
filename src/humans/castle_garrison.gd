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


## Nobody but horses left.
func is_cleared() -> bool:
	return full_total() - int(full.get(HORSE, 0)) > 0 and total() - count(HORSE) <= 0


## A human of `role` died.
func died(role: StringName) -> void:
	if left.has(role) and int(left[role]) > 0:
		left[role] = int(left[role]) - 1
		version += 1


## Back to full strength.
func fill() -> void:
	left = full.duplicate()
	version += 1


## Nobody left.
func empty() -> void:
	for role: StringName in full:
		left[role] = 0
	version += 1


## Whether it differs from a full garrison (only those are saved, task 4).
func differs() -> bool:
	for role: StringName in full:
		if count(role) != int(full[role]):
			return true
	return false


## The save record (castles.json): {"garrison": {role: count}}.
func to_save() -> Dictionary:
	var g := {}
	for role: StringName in full:
		g[String(role)] = count(role)
	return {"garrison": g}


## Takes the counts from a save record: roles the style no longer has are
## dropped, counts kept within 0..full.
func from_save(record: Dictionary) -> void:
	var g: Variant = record.get("garrison", {})
	if not g is Dictionary:
		return
	for role: Variant in g:
		var r := StringName(str(role))
		if full.has(r):
			left[r] = clampi(int(g[role]), 0, int(full[r]))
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

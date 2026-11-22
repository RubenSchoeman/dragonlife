class_name FarmHerds
extends RefCounted
## One farm's animals as counts (as CastleGarrison for a castle): how many
## heads of each pen's kind it should have (its style's `pens`) and how many
## are left. Live animals are spawned from these near players
## (FarmAnimalService). Plain class. See docs/design/farms.md, "Phase 25".

var farm_id := &""
## kind (fauna id) -> heads when full, and heads left.
var full := {}
var left := {}
## kind -> [stock, at] of what its pen gives (ProduceRules; none = full).
var produce := {}
## kind -> progress toward its next head regrown (0..1; saved "pen_regrow").
var regrow := {}
## Goes up on every change (the farm state record is sent again).
var version := 0


## Full herds for `site` (its style's pens).
static func of(site: FarmSite) -> FarmHerds:
	var h := FarmHerds.new()
	h.farm_id = site.id
	if site.def != null:
		for kind: Variant in site.def.pens:
			h.full[StringName(str(kind))] = int(site.def.pens[kind])
	h.left = h.full.duplicate()
	return h


## Heads of `kind` left.
func count(kind: StringName) -> int:
	return int(left.get(kind, 0))


## Heads left of every kind.
func total() -> int:
	var n := 0
	for kind: StringName in left:
		n += int(left[kind])
	return n


## One of `kind` is gone (killed, strayed, run off).
func died(kind: StringName) -> void:
	if left.has(kind):
		left[kind] = maxi(int(left[kind]) - 1, 0)
		version += 1


## Every head of `kind` is gone (its pen broken open).
func empty(kind: StringName) -> void:
	if left.has(kind):
		left[kind] = 0
		version += 1


## Back to full.
func fill() -> void:
	left = full.duplicate()
	version += 1


## `days` of in-game time pass: each kind with at least FarmWork.KEEP
## heads left and some missing gets one back a day. Returns kind -> heads
## back.
func regrow_heads(days: float) -> Dictionary:
	var out := {}
	for kind: StringName in full:
		if count(kind) < FarmWork.KEEP or count(kind) >= int(full[kind]):
			regrow.erase(kind)
			continue
		if days <= 0.0:
			continue
		var p := float(regrow.get(kind, 0.0)) + days
		var n := 0
		while p >= 1.0 and count(kind) < int(full[kind]):
			p -= 1.0
			left[kind] = count(kind) + 1
			n += 1
		if count(kind) >= int(full[kind]):
			regrow.erase(kind)
		else:
			regrow[kind] = p
		if n > 0:
			out[kind] = n
			version += 1
	return out


## Units of what `kind`'s pen gives in stock at in-game hour `now`.
func stock(kind: StringName, now: float) -> float:
	return ProduceRules.stock_at(produce.get(kind, []), count(kind), FaunaDef.find(kind), now)


## Takes up to `n` whole units of `kind`'s produce at hour `now`; returns
## how many.
func take(kind: StringName, n: int, now: float) -> int:
	var def := FaunaDef.find(kind)
	if not ProduceRules.gives(def):
		return 0
	var out := ProduceRules.take(produce.get(kind, []), n, count(kind), def, now)
	produce[kind] = out[0]
	version += 1
	return int(out[1])


## Whether it differs from the seed (what is saved).
func differs() -> bool:
	if not produce.is_empty():
		return true
	for kind: StringName in full:
		if count(kind) != int(full[kind]):
			return true
	return false


## {"pens": {kind: heads left}, "produce": {kind: [stock, at]}}
## (farms.json, task 4).
func to_save() -> Dictionary:
	var pens := {}
	for kind: StringName in left:
		pens[String(kind)] = int(left[kind])
	var out := {"pens": pens}
	if not produce.is_empty():
		var p := {}
		for kind: StringName in produce:
			p[String(kind)] = [float(produce[kind][0]), float(produce[kind][1])]
		out["produce"] = p
	if not regrow.is_empty():
		var r := {}
		for kind: StringName in regrow:
			r[String(kind)] = snappedf(float(regrow[kind]), 0.0001)
		out["pen_regrow"] = r
	return out


## Takes a saved record; kinds the style no longer keeps are dropped and
## counts are capped at full.
func from_save(data: Dictionary) -> void:
	version += 1
	var pens: Variant = data.get("pens", {})
	if not pens is Dictionary:
		return
	for kind: Variant in pens:
		var k := StringName(str(kind))
		if full.has(k):
			left[k] = clampi(int(pens[kind]), 0, int(full[k]))
	var got: Variant = data.get("produce", {})
	if got is Dictionary:
		for kind: Variant in got:
			var k := StringName(str(kind))
			var rec: Variant = got[kind]
			if full.has(k) and rec is Array and (rec as Array).size() >= 2:
				produce[k] = [float(rec[0]), float(rec[1])]
	var r: Variant = data.get("pen_regrow", {})
	if r is Dictionary:
		for kind: Variant in r:
			var k := StringName(str(kind))
			if full.has(k):
				regrow[k] = clampf(float(r[kind]), 0.0, 0.9999)


func describe() -> String:
	var parts := PackedStringArray()
	for kind: StringName in full:
		parts.append("%s %d/%d" % [kind, count(kind), int(full[kind])])
	return ", ".join(parts)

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


## Every head of `kind` is gone (its pen broken open).
func empty(kind: StringName) -> void:
	if left.has(kind):
		left[kind] = 0


## Back to full.
func fill() -> void:
	left = full.duplicate()


## Whether it differs from the seed (what is saved).
func differs() -> bool:
	for kind: StringName in full:
		if count(kind) != int(full[kind]):
			return true
	return false


## {"pens": {kind: heads left}} (farms.json, task 4).
func to_save() -> Dictionary:
	var pens := {}
	for kind: StringName in left:
		pens[String(kind)] = int(left[kind])
	return {"pens": pens}


## Takes a saved record; kinds the style no longer keeps are dropped and
## counts are capped at full.
func from_save(data: Dictionary) -> void:
	var pens: Variant = data.get("pens", {})
	if not pens is Dictionary:
		return
	for kind: Variant in pens:
		var k := StringName(str(kind))
		if full.has(k):
			left[k] = clampi(int(pens[kind]), 0, int(full[k]))


func describe() -> String:
	var parts := PackedStringArray()
	for kind: StringName in full:
		parts.append("%s %d/%d" % [kind, count(kind), int(full[kind])])
	return ", ".join(parts)

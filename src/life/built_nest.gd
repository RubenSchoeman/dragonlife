class_name BuiltNest
extends RefCounted
## A nest a player built: the server's record, copied to every client and
## saved in nests.json. Plain data. See docs/design/nesting.md.

var id := 0
## Name of the player it belongs to.
var owner := ""
## Name of the player it shares it with: a pair of players (task 7; "" =
## none). Both may lay, warm and feed; either lives on as its young.
var partner := ""
## Species id of its builder.
var species: StringName = &""
## The middle of the nest floor.
var position := Vector3.ZERO
var yaw := 0.0
## How good the place is (NestRules.quality when it was built), 0..1;
## `worth()` adds the comfort of its materials.
var quality := 0.0
## In-game day it was founded on (WorldClock days, with fraction).
var founded_day := 0.0
## Material id (String: a part or thing id) -> how many were brought
## (NestRules.comfort).
var materials := {}
## Its player's mate, the guardian of the nest ({} = none; MateService):
## {"species": String, "elements": [String] (Phase 31), "health": float (-1 = full), "seed": int, "cell":
## [x, y] of the wild territory it came from ([] = none: it stays empty
## while the mate lives), "since_day": float}.
var mate := {}
## Its eggs and young (BroodService), oldest first: {"id": int, "species":
## String (its body), "kin": String (the other parent's species), "elements":
## [String] (Phase 31, LineageRules), "age": float days, "health": float (-1 = full), "hunger": float,
## "warmth": float, "seed": int, "laid_day": float}.
var young: Array[Dictionary] = []
## The id the next egg gets (unique in this nest).
var next_young := 1
## The day its current clutch began (NO_CLUTCH = never) and eggs laid in it
## (BroodRules).
var clutch_day := NO_CLUTCH
var clutch_laid := 0
## Young raised in it that grew up and left.
var raised := 0
## A raid is coming (the war horn sounded) and not over yet: the home
## marker shows a raid sign. Server state from RaidService; sent to
## clients, not saved (the timer is, in castles.json).
var raid_warned := false
## Lines about raids that came while none of its players was in the game
## (RaidService tells them when one comes back). Saved; not sent.
var raid_news := PackedStringArray()

## `clutch_day` of a nest that never had a clutch.
const NO_CLUTCH := -1000.0


func has_mate() -> bool:
	return not mate.is_empty()


func has_partner() -> bool:
	return partner != ""


## Whether a player (by name) owns it, alone or as one of a pair.
func belongs_to(player_name: String) -> bool:
	return player_name != "" and (owner == player_name or partner == player_name)


## Its players: the owner, and the partner of a pair.
func owners() -> PackedStringArray:
	return PackedStringArray([owner, partner]) if partner != "" else PackedStringArray([owner])


## The other one of a pair to `player_name` ("" = none).
func other_of(player_name: String) -> String:
	if owner == player_name:
		return partner
	return owner if partner == player_name else ""


## How many of its young are still eggs.
func egg_count() -> int:
	var n := 0
	for y in young:
		if GrowthRules.stage_for(float(y.get("age", 0.0))).is_egg:
			n += 1
	return n


## "2 eggs, 1 hatchling" (empty with none).
func describe_young() -> String:
	var counts := {}
	var order: Array[String] = []
	for y in young:
		var stage := GrowthRules.stage_for(float(y.get("age", 0.0)))
		var name := stage.display_name.to_lower() if stage.display_name != "" else String(stage.id)
		if not counts.has(name):
			order.append(name)
		counts[name] = int(counts.get(name, 0)) + 1
	var parts := PackedStringArray()
	for name in order:
		var c: int = counts[name]
		parts.append("%d %s%s" % [c, name, "" if c == 1 else "s"])
	return ", ".join(parts)


## Its young record with this id, or {}.
func young_by_id(young_id: int) -> Dictionary:
	for y in young:
		if int(y.get("id", 0)) == young_id:
			return y
	return {}


func to_dict() -> Dictionary:
	var out := {"id": id, "owner": owner, "partner": partner, "species": String(species), "position": [position.x, position.y, position.z], "yaw": yaw,
			"quality": quality, "founded_day": founded_day, "materials": materials.duplicate(), "mate": mate.duplicate(true),
			"young": young.duplicate(true), "next_young": next_young, "clutch_day": clutch_day, "clutch_laid": clutch_laid, "raised": raised}
	if not raid_news.is_empty():
		out["raid_news"] = Array(raid_news)
	return out


## A nest from a saved dictionary, or null when it is not one.
static func from_dict(d: Dictionary) -> BuiltNest:
	var a: Variant = d.get("position")
	if not (a is Array) or (a as Array).size() != 3 or int(d.get("id", 0)) <= 0 or str(d.get("species", "")) == "":
		return null
	var n := BuiltNest.new()
	n.id = int(d["id"])
	n.owner = str(d.get("owner", ""))
	n.partner = str(d.get("partner", ""))
	n.species = StringName(str(d["species"]))
	n.position = Vector3(a[0], a[1], a[2])
	n.yaw = float(d.get("yaw", 0.0))
	n.quality = float(d.get("quality", 0.0))
	n.founded_day = float(d.get("founded_day", 0.0))
	var m: Variant = d.get("materials", {})
	if m is Dictionary:
		for key: Variant in m:
			n.materials[str(key)] = int(m[key])
	var mate_d: Variant = d.get("mate", {})
	if mate_d is Dictionary and str((mate_d as Dictionary).get("species", "")) != "":
		n.mate = (mate_d as Dictionary).duplicate(true)
	n._young_from(d.get("young", []))
	n.next_young = maxi(int(d.get("next_young", 1)), 1)
	n.clutch_day = float(d.get("clutch_day", NO_CLUTCH))
	n.clutch_laid = int(d.get("clutch_laid", 0))
	n.raised = int(d.get("raised", 0))
	var news: Variant = d.get("raid_news", [])
	if news is Array:
		for line: Variant in news:
			n.raid_news.append(str(line))
	return n


func _young_from(list: Variant) -> void:
	young.clear()
	if not (list is Array):
		return
	for e: Variant in list:
		if e is Dictionary and int((e as Dictionary).get("id", 0)) > 0 and str((e as Dictionary).get("species", "")) != "":
			var y := (e as Dictionary).duplicate(true)
			y["id"] = int(y["id"])
			young.append(y)
			next_young = maxi(next_young, int(y["id"]) + 1)


## The record sent to clients.
func to_record() -> Array:
	return [id, owner, String(species), position, yaw, quality, founded_day, materials, mate, young, clutch_day, clutch_laid, raised, partner, raid_warned]


static func from_record(r: Array) -> BuiltNest:
	if r.size() < 8 or not (r[0] is int and r[3] is Vector3 and r[7] is Dictionary):
		return null
	var n := BuiltNest.new()
	n.id = r[0]
	n.owner = str(r[1])
	n.species = StringName(str(r[2]))
	n.position = r[3]
	n.yaw = float(r[4])
	n.quality = float(r[5])
	n.founded_day = float(r[6])
	n.materials = (r[7] as Dictionary).duplicate()
	if r.size() > 8 and r[8] is Dictionary:
		n.mate = (r[8] as Dictionary).duplicate(true)
	if r.size() > 12:
		n._young_from(r[9])
		n.clutch_day = float(r[10])
		n.clutch_laid = int(r[11])
		n.raised = int(r[12])
	if r.size() > 13:
		n.partner = str(r[13])
	if r.size() > 14:
		n.raid_warned = r[14] == true
	return n


func describe() -> String:
	return "nest %d of %s (%s) at (%.0f, %.0f, %.0f), place %d %%, comfort %d %%, quality %d %%, founded on day %.1f" % [id, owner, species,
			position.x, position.y, position.z, roundi(quality * 100.0), roundi(comfort() * 100.0), roundi(worth() * 100.0), founded_day] + ("" if partner == "" else ", shared with %s" % partner) + ("" if mate.is_empty() else ", a %s mate since day %.1f" % [mate.get("species", ""), float(mate.get("since_day", 0.0))])


## Share (0..1) of its species' wanted materials it holds (NestRules.comfort).
func comfort() -> float:
	var def := NestDef.of(species)
	return NestRules.comfort(def, materials) if def != null else 1.0


## The site's quality scaled by its comfort: what later tasks use.
func worth() -> float:
	return NestRules.nest_quality(quality, comfort())


## Takes in one `material` (part or thing id); false when its species does
## not want (more of) it.
func take(material: StringName) -> bool:
	var def := NestDef.of(species)
	if def == null or NestRules.still_wanted(def, materials, material) <= 0:
		return false
	materials[String(material)] = int(materials.get(String(material), 0)) + 1
	return true

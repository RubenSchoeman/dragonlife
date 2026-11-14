class_name BuiltNest
extends RefCounted
## A nest a player built: the server's record, copied to every client and
## saved in nests.json. Plain data. See docs/design/nesting.md.

var id := 0
## Name of the player it belongs to.
var owner := ""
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
## {"species": String, "health": float (-1 = full), "seed": int, "cell":
## [x, y] of the wild territory it came from ([] = none: it stays empty
## while the mate lives), "since_day": float}.
var mate := {}


func has_mate() -> bool:
	return not mate.is_empty()


func to_dict() -> Dictionary:
	return {"id": id, "owner": owner, "species": String(species), "position": [position.x, position.y, position.z], "yaw": yaw,
			"quality": quality, "founded_day": founded_day, "materials": materials.duplicate(), "mate": mate.duplicate(true)}


## A nest from a saved dictionary, or null when it is not one.
static func from_dict(d: Dictionary) -> BuiltNest:
	var a: Variant = d.get("position")
	if not (a is Array) or (a as Array).size() != 3 or int(d.get("id", 0)) <= 0 or str(d.get("species", "")) == "":
		return null
	var n := BuiltNest.new()
	n.id = int(d["id"])
	n.owner = str(d.get("owner", ""))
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
	return n


## The record sent to clients.
func to_record() -> Array:
	return [id, owner, String(species), position, yaw, quality, founded_day, materials, mate]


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
	return n


func describe() -> String:
	return "nest %d of %s (%s) at (%.0f, %.0f, %.0f), place %d %%, comfort %d %%, quality %d %%, founded on day %.1f" % [id, owner, species,
			position.x, position.y, position.z, roundi(quality * 100.0), roundi(comfort() * 100.0), roundi(worth() * 100.0), founded_day] + ("" if mate.is_empty() else ", a %s mate since day %.1f" % [mate.get("species", ""), float(mate.get("since_day", 0.0))])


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

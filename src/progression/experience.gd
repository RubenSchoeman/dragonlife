class_name Experience
extends RefCounted
## A dragon's experience in this life: total XP and the upgrades bought
## (id -> rank, from task 2). The server's copy is the real one; the
## owner's client holds a copy. See docs/design/levelling.md.

var xp := 0.0
var upgrades := {}


## A fresh life.
func clear() -> void:
	xp = 0.0
	upgrades.clear()


func level() -> int:
	return LevelRules.level_for(xp)


func to_dict() -> Dictionary:
	return {"xp": snappedf(xp, 0.001), "upgrades": upgrades.duplicate()}


func from_dict(d: Dictionary) -> void:
	xp = maxf(float(d.get("xp", 0.0)), 0.0)
	var u: Variant = d.get("upgrades", {})
	upgrades = {}
	if u is Dictionary:
		for k: Variant in u:
			upgrades[String(k)] = maxi(int(u[k]), 0)

class_name ThingHarvest
extends PlantHarvest
## How many things (dry grass, sticks: `FloraDef.gives`) are left on the
## plants dragons have knocked them off. Like PlantHarvest, but counts
## `gives_count` and grows back over `gives_regrow_seconds`. Server only,
## not saved. See docs/design/nesting.md "Materials and comfort".


## True when a whole thing can be knocked off the plant now.
func can_give(plant_key: String, def: FloraDef, now: float) -> bool:
	return def.gives != &"" and left(plant_key, def, now) >= 1.0


## Takes one thing off the plant; true if there was one.
func give(plant_key: String, def: FloraDef, now: float) -> bool:
	if not can_give(plant_key, def, now):
		return false
	take(plant_key, def, 1.0, now)
	return true


func _full(def: FloraDef) -> float:
	return def.gives_count


func _regrow_time(def: FloraDef) -> float:
	return def.gives_regrow_seconds

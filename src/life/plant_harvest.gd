class_name PlantHarvest
extends RefCounted
## How much food is left on the plants dragons have eaten from. Plants are
## deterministic (FloraScatter), so a plant is named by a key; untouched
## plants are full. Eaten plants grow their food back linearly over
## `FloraDef.regrow_seconds`. Plain rules, server only, not saved.
## See docs/design/fauna.md.

## A plant with less than this many servings on it counts as bare (so a
## dragon does not nibble the regrowth as it comes).
const MIN_SERVINGS := 0.25

## key -> [servings left, time (s) of that value]
var _eaten := {}


static func key(cell: Vector2i, flora_id: StringName, index: int) -> String:
	return "%d,%d,%s,%d" % [cell.x, cell.y, flora_id, index]


## Servings left on a plant at time `now` (s).
func left(plant_key: String, def: FloraDef, now: float) -> float:
	var full := _full(def)
	var e: Array = _eaten.get(plant_key, [])
	if e.is_empty():
		return full
	var grown: float = e[0] + full * (now - float(e[1])) / maxf(_regrow_time(def), 0.001)
	if grown >= full:
		_eaten.erase(plant_key)
		return full
	return grown


## True when there is enough on the plant to eat.
func can_eat(plant_key: String, def: FloraDef, now: float) -> bool:
	return left(plant_key, def, now) >= minf(MIN_SERVINGS, _full(def))


## Eats up to `servings` from the plant; returns how much was eaten.
func take(plant_key: String, def: FloraDef, servings: float, now: float) -> float:
	var have := left(plant_key, def, now)
	var eaten := clampf(servings, 0.0, have)
	if eaten > 0.0:
		_eaten[plant_key] = [have - eaten, now]
	return eaten


## Strips a plant bare (burnt); returns the servings that were on it.
func strip(plant_key: String, def: FloraDef, now: float) -> float:
	return take(plant_key, def, _full(def), now)


## Makes an eaten plant full again at once (watered); true if it was not full.
func regrow(plant_key: String) -> bool:
	return _eaten.erase(plant_key)


## Plants not full right now (for tests and the `plants` command).
func eaten_count() -> int:
	return _eaten.size()


## How much a full plant holds (servings here; a subclass may count
## something else).
func _full(def: FloraDef) -> float:
	return def.servings


func _regrow_time(def: FloraDef) -> float:
	return def.regrow_seconds

class_name FoodItem
extends RefCounted
## One edible thing lying in the world or carried: a lump of food, or a
## corpse (`fauna` set). The server's record is the real one; clients get
## copies of the items near them (EntitySync). See docs/design/fauna.md.

var id := 0
var def: FoodDef
var position := Vector3.ZERO
## Share of the item not yet eaten, 1 = whole.
var left := 1.0
## How many whole portions of `def` the item is worth (a corpse: its meat).
var portions := 1.0
## Corpse of this fauna id (drawn as the animal lying on its side), or "".
var fauna: StringName = &""
## Size of the animal (corpses), else 1.
var scale := 1.0
## Net id of the dragon carrying it in its mouth (0 = lying on the ground).
var carried_by := 0
## World time (s) when it rots away (0 = never).
var rot_at := 0.0
## Cooked by fire breath (worth more food; only once).
var cooked := false
## Frozen by frost breath until this world time (s); the rot clock is
## pushed back while frozen (0 = not frozen).
var frozen_until := 0.0
## Bumped on every change clients must hear about (left, position, carrier).
var version := 0


func _init(p_id: int = 0, p_def: FoodDef = null, p_position: Vector3 = Vector3.ZERO, p_left: float = 1.0) -> void:
	id = p_id
	def = p_def
	position = p_position
	left = p_left


## True once a rotting item (a corpse) has reached `rot_at` (world time, s).
func is_rotten(world_seconds: float) -> bool:
	return rot_at > 0.0 and world_seconds >= rot_at


func is_frozen(world_seconds: float) -> bool:
	return frozen_until > world_seconds


## How it is drawn: 0 plain, 1 cooked, 2 frozen (frozen wins).
func look(world_seconds: float) -> int:
	if is_frozen(world_seconds):
		return 2
	return 1 if cooked else 0


## Food the whole (uneaten) item gives.
func total_food() -> float:
	return def.food * portions


func total_water() -> float:
	return def.water * portions


## Weight (kg) for carrying: a corpse weighs what its animal did; a lump of
## food weighs 10 kg per portion.
func mass() -> float:
	var fdef := ContentRegistry.get_def("fauna", fauna) as FaunaDef if fauna != &"" else null
	var whole := fdef.mass_for(scale) if fdef != null else 10.0 * portions
	return whole * maxf(left, 0.2)


## For entities.json.
func to_dict() -> Dictionary:
	return {"kind": "food", "food": String(def.id), "position": [position.x, position.y, position.z], "left": snappedf(left, 0.001),
			"portions": snappedf(portions, 0.001), "fauna": String(fauna), "scale": snappedf(scale, 0.001), "rot_at": snappedf(rot_at, 0.1),
			"cooked": cooked, "frozen_until": snappedf(frozen_until, 0.1)}


## From entities.json; null if it is not a known food.
static func from_dict(d: Dictionary) -> FoodItem:
	if d.get("kind", "") != "food":
		return null
	var food := FoodDef.load_by_id(StringName(str(d.get("food", ""))))
	var a: Array = d.get("position", [])
	if food == null or a.size() != 3:
		return null
	var item := FoodItem.new(0, food, Vector3(a[0], a[1], a[2]), clampf(float(d.get("left", 1.0)), 0.0, 1.0))
	item.portions = maxf(float(d.get("portions", 1.0)), 0.0)
	item.fauna = StringName(str(d.get("fauna", "")))
	if item.fauna != &"" and not ContentRegistry.has("fauna", item.fauna):
		item.fauna = &""
	item.scale = clampf(float(d.get("scale", 1.0)), 0.1, 10.0)
	item.rot_at = float(d.get("rot_at", 0.0))
	item.cooked = bool(d.get("cooked", false))
	item.frozen_until = float(d.get("frozen_until", 0.0))
	return item


## What clients are sent (EntitySync): everything they draw. `shown`:
## `look()` now (clients draw it, they do not keep the world clock's
## frozen time).
var shown := 0


func to_record() -> Array:
	return [id, String(def.id), position, left, portions, String(fauna), scale, carried_by, shown]


## A client's copy from `to_record()`; null if the food is unknown here.
static func from_record(r: Array) -> FoodItem:
	if r.size() < 8:
		return null
	var food := FoodDef.load_by_id(StringName(str(r[1])))
	if food == null:
		return null
	var item := FoodItem.new(int(r[0]), food, r[2], float(r[3]))
	item.portions = float(r[4])
	item.fauna = StringName(str(r[5]))
	item.scale = float(r[6])
	item.carried_by = int(r[7])
	item.shown = int(r[8]) if r.size() > 8 else 0
	return item

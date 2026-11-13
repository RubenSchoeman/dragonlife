class_name FoodItem
extends RefCounted
## One piece of food lying in the world (placeholder until Phase 6 fauna and
## carcasses). The server's record is the real one.

var id := 0
var def: FoodDef
var position := Vector3.ZERO
## Share of the item not yet eaten, 1 = whole.
var left := 1.0


func _init(p_id: int = 0, p_def: FoodDef = null, p_position: Vector3 = Vector3.ZERO, p_left: float = 1.0) -> void:
	id = p_id
	def = p_def
	position = p_position
	left = p_left


## For entities.json.
func to_dict() -> Dictionary:
	return {"kind": "food", "food": String(def.id), "position": [position.x, position.y, position.z], "left": snappedf(left, 0.001)}


## From entities.json; null if it is not a known food.
static func from_dict(d: Dictionary) -> FoodItem:
	if d.get("kind", "") != "food":
		return null
	var food := FoodDef.load_by_id(StringName(str(d.get("food", ""))))
	var a: Array = d.get("position", [])
	if food == null or a.size() != 3:
		return null
	return FoodItem.new(0, food, Vector3(a[0], a[1], a[2]), clampf(float(d.get("left", 1.0)), 0.0, 1.0))

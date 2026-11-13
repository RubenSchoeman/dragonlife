class_name Interest
extends RefCounted
## Which entities one client is told about: those near its own dragon. An
## entity enters within `enter_range` and leaves only past `leave_range`, so
## one at the border does not flicker in and out. Plain rules.

const ENTER_RANGE := 1500.0
const LEAVE_RANGE := 1700.0

var enter_range := ENTER_RANGE
var leave_range := LEAVE_RANGE
## Ids the client currently knows about.
var visible := {}


## `positions`: id -> Vector3 of every candidate (not the client's own).
## Updates `visible` and returns {"enter": [ids], "leave": [ids]}.
## Ids missing from `positions` (removed entities) leave too.
func update(viewer: Vector3, positions: Dictionary) -> Dictionary:
	var entered: Array[int] = []
	var left: Array[int] = []
	for id: int in visible.keys():
		if not positions.has(id) or viewer.distance_to(positions[id]) > leave_range:
			visible.erase(id)
			left.append(id)
	for id: int in positions:
		if not visible.has(id) and viewer.distance_to(positions[id]) <= enter_range:
			visible[id] = true
			entered.append(id)
	return {"enter": entered, "leave": left}


func sees(id: int) -> bool:
	return visible.has(id)


## Forget an entity without reporting it (it was removed and the client told).
func forget(id: int) -> void:
	visible.erase(id)

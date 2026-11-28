class_name PatchSpot
extends RefCounted
## One ground patch in the world (PatchDef): where it lies and how long.
## Held by PatchField; plain data. See docs/design/kin.md, "Part b".

var id := 0
var def: PatchDef
## Its foot: on the ground, or on the water surface for a water patch.
var position := Vector3.ZERO
var on_water := false
## The dragon that laid it (net id; 0: none): credited with what it kills.
var by := 0
## Seconds (the field's clock) it was laid and ends.
var started := 0.0
var ends := 0.0
## Hash cells it is filed under (PatchField).
var cells: Array[Vector2i] = []


## Whether a body of radius `r` centred at `point` is in it: within its
## radius across and between a little under its foot and `height` over it.
func covers(point: Vector3, r: float = 0.0) -> bool:
	var dx := point.x - position.x
	var dz := point.z - position.z
	var reach := def.radius + r
	if dx * dx + dz * dz > reach * reach:
		return false
	return point.y >= position.y - 1.0 - r and point.y <= position.y + def.height + r


## What a client needs: [id, patch id, foot, on water, seconds left, age].
func to_record(now: float) -> Array:
	return [id, String(def.id), position, on_water, snappedf(ends - now, 0.01), snappedf(now - started, 0.01)]


## A patch from a record (to_record), on the reader's clock `now`; null if
## the record is bad or its kind unknown.
static func from_record(r: Array, now: float) -> PatchSpot:
	if r.size() < 6:
		return null
	var def := PatchDef.load_by_id(StringName(r[1]))
	if def == null:
		return null
	var s := PatchSpot.new()
	s.id = int(r[0])
	s.def = def
	s.position = r[2]
	s.on_water = bool(r[3])
	s.ends = now + float(r[4])
	s.started = now - float(r[5])
	return s

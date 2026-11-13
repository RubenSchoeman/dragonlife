class_name EditLog
extends RefCounted
## The ordered list of terrain edits of a world (the server's is the truth),
## which of them still wait to be applied here, and a lookup of ops by 64 m
## cell. No scene-tree dependency. See docs/design/digging.md.

const CELL := 64.0

var ops: Array[DigOp] = []
## Cell (Vector2i) -> Array of op indices touching that cell.
var _by_cell := {}
## Cell of an op's centre (Vector2i) -> Array of op indices not applied yet.
var _pending := {}
var pending_count := 0


func size() -> int:
	return ops.size()


static func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL), floori(z / CELL))


## Appends an op (pending until `mark_applied`); returns its index.
func add(op: DigOp) -> int:
	var index := ops.size()
	ops.append(op)
	var box := op.bounds()
	var lo := cell_of(box.position.x, box.position.z)
	var hi := cell_of(box.end.x, box.end.z)
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			var key := Vector2i(cx, cz)
			if not _by_cell.has(key):
				_by_cell[key] = []
			_by_cell[key].append(index)
	var home := cell_of(op.center.x, op.center.z)
	if not _pending.has(home):
		_pending[home] = []
	_pending[home].append(index)
	pending_count += 1
	return index


## Indices of not-yet-applied ops whose centre is in `cell` (a copy).
func pending_in(cell: Vector2i) -> Array:
	return (_pending.get(cell, []) as Array).duplicate()


func mark_applied(index: int) -> void:
	var cell := cell_of(ops[index].center.x, ops[index].center.z)
	var list: Array = _pending.get(cell, [])
	var at := list.find(index)
	if at == -1:
		return
	list.remove_at(at)
	pending_count -= 1
	if list.is_empty():
		_pending.erase(cell)


func is_pending(index: int) -> bool:
	return (_pending.get(cell_of(ops[index].center.x, ops[index].center.z), []) as Array).has(index)


## True when an op that is not applied yet could change terrain within
## `radius` of `pos`.
func has_pending_near(pos: Vector3, radius: float) -> bool:
	if pending_count == 0:
		return false
	var reach := radius + DigOp.MAX_RADIUS + 1.0
	var lo := cell_of(pos.x - reach, pos.z - reach)
	var hi := cell_of(pos.x + reach, pos.z + reach)
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			for index: int in _pending.get(Vector2i(cx, cz), []):
				var op := ops[index]
				if op.center.distance_to(pos) <= op.radius + radius + 1.0:
					return true
	return false


## True when `pos` lies inside a dug sphere (shrunk by `margin`).
func is_dug(pos: Vector3, margin: float = 0.0) -> bool:
	for index: int in _by_cell.get(cell_of(pos.x, pos.z), []):
		var op := ops[index]
		if op.center.distance_to(pos) < op.radius - margin:
			return true
	return false


## `sdf` (terrain value at `pos` before edits: negative = solid) with every
## dug sphere carved out, the same way the voxel terrain applies them.
func carve(pos: Vector3, sdf: float) -> float:
	for index: int in _by_cell.get(cell_of(pos.x, pos.z), []):
		var op := ops[index]
		sdf = maxf(sdf, op.radius - op.center.distance_to(pos))
	return sdf


## Cells (Vector2i) an op touches.
func cells_of(op: DigOp) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var box := op.bounds()
	var lo := cell_of(box.position.x, box.position.z)
	var hi := cell_of(box.end.x, box.end.z)
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			out.append(Vector2i(cx, cz))
	return out


## Ops [from, to) packed back to back.
func pack_range(from: int, to: int) -> PackedByteArray:
	to = mini(to, ops.size())
	var buf := PackedByteArray()
	buf.resize(maxi(to - from, 0) * DigOp.SIZE)
	for i in range(from, to):
		ops[i].pack_into(buf, (i - from) * DigOp.SIZE)
	return buf


## Ops packed by `pack_range`; null entries are dropped (unknown kinds).
static func unpack_all(buf: PackedByteArray) -> Array[DigOp]:
	var out: Array[DigOp] = []
	for at in range(0, buf.size() - DigOp.SIZE + 1, DigOp.SIZE):
		var op := DigOp.unpack(buf, at)
		if op != null:
			out.append(op)
	return out

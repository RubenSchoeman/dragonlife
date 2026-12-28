class_name CaveDecorLayer
extends Node3D
## Draws cave decorations (`CaveDecor`) round the camera while it is below the
## land's surface: cells within RANGE placed on worker threads, one
## MultiMesh per kind and cell; pieces in dug holes are hidden. Glowing kinds
## light their surroundings through a small pool of lights near the camera.
## Thin node; see docs/design/caves.md, "Decor".

## Cells within this (m, flat) of the camera are drawn; dropped past RANGE + CELL.
const RANGE := 96.0
const MAX_TASKS := 2
## The camera counts as underground this far (m) below the land's surface.
const UNDER := 2.0
## Lights for glowing pieces: how many, how far from the camera, their reach.
const LIGHTS := 8
const LIGHT_REACH := 45.0
const LIGHT_RANGE := 9.0
const LIGHT_SHARE := 0.6
const LIGHT_EVERY := 0.4

var shape: TerrainShape
var world_seed := 1
var defs: Array = []
var edit_log: EditLog
var enabled := true

var _meshes := {}  # id -> ArrayMesh
var _cells := {}  # Vector2i -> Array of MultiMeshInstance3D
var _glow := {}  # Vector2i -> Array of [Vector3, CaveDecorDef]
var _tasks := {}  # Vector2i -> task id
var _done: Array = []
var _lights: Array[OmniLight3D] = []
var _since_lights := INF
var _focus := Vector3.INF


func _init(p_shape: TerrainShape, p_seed: int, p_defs: Array, p_edit_log: EditLog) -> void:
	shape = p_shape
	world_seed = p_seed
	defs = p_defs
	edit_log = p_edit_log
	for d: CaveDecorDef in defs:
		_meshes[d.id] = CaveDecorMeshes.build(d)
	for i in LIGHTS:
		var light := OmniLight3D.new()
		light.shadow_enabled = false
		light.omni_range = LIGHT_RANGE
		light.visible = false
		_lights.append(light)
		add_child(light)


## Call every frame with the camera position.
func update_focus(pos: Vector3, delta: float) -> void:
	_focus = pos
	var under := enabled and shape.height_at(pos.x, pos.z) - pos.y > UNDER
	visible = under
	for item in _done:
		_show(item[0], item[1])
	_done.clear()
	if not under:
		return
	var here := CaveDecor.cell_of(pos.x, pos.z)
	var reach := int(ceil(RANGE / CaveDecor.CELL))
	var wanted: Array[Vector2i] = []
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var c := here + Vector2i(dx, dz)
			if _cell_distance(c, pos) <= RANGE and not _cells.has(c) and not _tasks.has(c):
				wanted.append(c)
	wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _cell_distance(a, pos) < _cell_distance(b, pos))
	for c in wanted:
		if _tasks.size() >= MAX_TASKS:
			break
		_tasks[c] = WorkerThreadPool.add_task(_place_in_thread.bind(c))
	for c: Vector2i in _cells.keys():
		if _cell_distance(c, pos) > RANGE + CaveDecor.CELL:
			_drop(c)
	_since_lights += delta
	if _since_lights >= LIGHT_EVERY:
		_since_lights = 0.0
		_place_lights(pos)


## A terrain edit landed: hide the pieces it dug away.
func on_edit(op: DigOp) -> void:
	var box := op.bounds()
	var lo := CaveDecor.cell_of(box.position.x, box.position.z)
	var hi := CaveDecor.cell_of(box.end.x, box.end.z)
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var c := Vector2i(x, z)
			for node: MultiMeshInstance3D in _cells.get(c, []):
				_filter(node.multimesh)
			_glow[c] = (_glow.get(c, []) as Array).filter(func(g: Array) -> bool: return not edit_log.is_dug(g[0]))


func piece_count() -> int:
	var n := 0
	for c: Vector2i in _cells:
		for node: MultiMeshInstance3D in _cells[c]:
			n += node.multimesh.instance_count
	return n


func cell_count() -> int:
	return _cells.size()


func lit_count() -> int:
	return _lights.filter(func(l: OmniLight3D) -> bool: return l.visible).size()


func is_settled() -> bool:
	return _tasks.is_empty() and _done.is_empty()


func _exit_tree() -> void:
	for c: Vector2i in _tasks:
		WorkerThreadPool.wait_for_task_completion(_tasks[c])
	_tasks.clear()


func _cell_distance(c: Vector2i, pos: Vector3) -> float:
	var centre := (Vector2(c) + Vector2(0.5, 0.5)) * CaveDecor.CELL
	return centre.distance_to(Vector2(pos.x, pos.z))


func _place_in_thread(c: Vector2i) -> void:
	var pieces := CaveDecor.place(shape, world_seed, c, defs)
	_placed.call_deferred(c, pieces)


func _placed(c: Vector2i, pieces: Dictionary) -> void:
	if _tasks.has(c):
		WorkerThreadPool.wait_for_task_completion(_tasks[c])
		_tasks.erase(c)
	_done.append([c, pieces])


func _show(c: Vector2i, pieces: Dictionary) -> void:
	_drop(c)
	if _focus != Vector3.INF and _cell_distance(c, _focus) > RANGE + CaveDecor.CELL:
		return
	var nodes: Array = []
	var glow: Array = []
	for d: CaveDecorDef in defs:
		var list: Array = pieces.get(d.id, [])
		if list.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _meshes[d.id]
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
			if d.glow_energy > 0.0:
				glow.append([(list[i] as Transform3D).origin, d])
		_filter(mm)
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		nodes.append(node)
	_cells[c] = nodes
	_glow[c] = glow.filter(func(g: Array) -> bool: return edit_log == null or not edit_log.is_dug(g[0]))


func _drop(c: Vector2i) -> void:
	for node: MultiMeshInstance3D in _cells.get(c, []):
		node.queue_free()
	_cells.erase(c)
	_glow.erase(c)


## Keeps only the pieces whose base was not dug away.
func _filter(mm: MultiMesh) -> void:
	if edit_log == null or edit_log.size() == 0:
		return
	var kept: Array[Transform3D] = []
	for i in mm.instance_count:
		var t := mm.get_instance_transform(i)
		if not edit_log.is_dug(t.origin):
			kept.append(t)
	if kept.size() == mm.instance_count:
		return
	mm.instance_count = kept.size()
	for i in kept.size():
		mm.set_instance_transform(i, kept[i])


## The lights go to the nearest glowing pieces.
func _place_lights(pos: Vector3) -> void:
	var near: Array = []
	for c: Vector2i in _glow:
		for g: Array in _glow[c]:
			var d := (g[0] as Vector3).distance_to(pos)
			if d < LIGHT_REACH:
				near.append([d, g])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in LIGHTS:
		var light := _lights[i]
		light.visible = i < near.size()
		if light.visible:
			var g: Array = near[i][1]
			var d: CaveDecorDef = g[1]
			light.position = (g[0] as Vector3) + Vector3.UP * 0.8
			light.light_color = d.glow_color
			light.light_energy = d.glow_energy * LIGHT_SHARE

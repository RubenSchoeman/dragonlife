class_name FloraLayer
extends Node3D
## Draws flora around a focus point (client only). Cells are scattered on
## worker threads and shown as one MultiMesh per cell and flora type.
## Two tiers: far types (trees) are kept out to FAR_RADIUS, near types to
## NEAR_RADIUS. See docs/design/world.md, "Flora".

const FLORA_ONE_SIDED := preload("res://src/world/shaders/flora_one_sided.gdshader")
const FLORA_TWO_SIDED := preload("res://src/world/shaders/flora_two_sided.gdshader")
const FAR_RADIUS := 640.0
const NEAR_RADIUS := 192.0
const MAX_TASKS := 8
const MAX_CELLS_SHOWN_PER_FRAME := 2
## A plant goes when its base is this close to a dug hole (m).
const DUG_MARGIN := 0.3

var shape: TerrainShape
var biomes: BiomeSet
var flora: FloraSet
## Plants whose base has been dug away are not drawn (set by World).
var edit_log: EditLog
## No plants on castles, farm yards and fields (set by World; null = none).
var castles: CastleSites
## No plants round the ancient trees' feet (null = none).
var trees: AncientTreeSites
var farms: FarmSites
## Nor on roads (set by World; null = none). A cell waits until the roads
## that may cross it are routed.
var roads: RoadNet

var _meshes := {}  # flora id -> ArrayMesh
var _materials: Array[ShaderMaterial] = []  # [one-sided, two-sided]
var _tiers: Array = []  # [near defs, far defs]
var _radius_cells: Array[int] = []
var _cells := {}  # Vector3i(cell x, cell z, tier) -> Array of MultiMeshInstance3D
var _tasks := {}  # same key -> WorkerThreadPool task id
var _queue: Array[Vector3i] = []
var _held: Array[Vector3i] = []  # waiting for roads to be routed
var _done: Array = []  # [key, {flora id -> multimesh buffer}] waiting to be shown
var _focus_cell := Vector2i(1 << 30, 0)
## Burnt plants, not drawn until they grow back: scatter cell ->
## PackedVector3Array of their feet (set_burnt).
var _burnt := {}
## Cells where burnt plants grew back, waiting to be scattered again.
var _regrow: Array[Vector2i] = []
var _plant_count := 0
## How far near plants are kept and drawn, as a ratio (the view distance option).
var _range_scale := 1.0
## How far trees (the far tier) are kept and drawn, as a ratio of FAR_RADIUS
## (the tree distance option).
var _tree_scale := 1.0


func _init(p_shape: TerrainShape, p_biomes: BiomeSet, p_flora: FloraSet) -> void:
	shape = p_shape
	biomes = p_biomes
	flora = p_flora
	_tiers = [flora.tier(false), flora.tier(true)]
	_set_radii()
	for two_sided in [false, true]:
		# Vertex colours as albedo, darkened in cloud shadows (cloud_shadow.gdshaderinc).
		var material := ShaderMaterial.new()
		material.shader = FLORA_TWO_SIDED if two_sided else FLORA_ONE_SIDED
		_materials.append(material)
	for def in flora.all():
		_meshes[def.id] = FloraMeshes.build(def)


## Call every frame with the camera position.
func update_focus(pos: Vector3) -> void:
	var cell := FloraScatter.cell_of(pos.x, pos.z)
	if cell != _focus_cell:
		_focus_cell = cell
		_refresh_wanted()
	if not _held.is_empty() and Engine.get_process_frames() % 8 == 0:
		var held := _held
		_held = []
		for key in held:
			if _wanted(key):
				_queue.append(key)  # popped next
	while not _queue.is_empty() and _tasks.size() < MAX_TASKS:
		var key: Vector3i = _queue.pop_back()
		if _wanted(key) and not _cells.has(key) and not _tasks.has(key):
			if not _start(key):
				_held.append(key)
	if not _regrow.is_empty() and Engine.get_process_frames() % 8 == 0:
		_rescatter_regrown()
	for i in mini(_done.size(), MAX_CELLS_SHOWN_PER_FRAME):
		var item: Array = _done.pop_front()
		_show(item[0], item[1])


## Starts scattering cell `key` on a worker; false if its roads are not
## routed yet.
func _start(key: Vector3i) -> bool:
	var at := Vector2i(key.x, key.y)
	if not FloraScatter.routes_ready(roads, at):
		return false
	var on := FloraScatter.castles_for(castles, at)
	var on_farms := FloraScatter.farms_for(farms, at)
	var on_roads := FloraScatter.roads_for(roads, at)
	var on_trees := FloraScatter.trees_for(trees, at)
	_tasks[key] = WorkerThreadPool.add_task(_scatter_in_thread.bind(key, on, on_farms, on_roads, on_trees))
	return true


## The plants burnt down right now (their feet; FireView). Plants newly
## burnt are taken out of the drawn buffers at once (as dug-away ones, no
## re-scatter, so nothing can miss them); a cell where a plant grew back is
## scattered again (retried until its roads are routed).
func set_burnt(feet: PackedVector3Array) -> void:
	var by_cell := {}
	for p in feet:
		var c := FloraScatter.cell_of(p.x, p.z)
		var arr: PackedVector3Array = by_cell.get(c, PackedVector3Array())
		arr.append(p)
		by_cell[c] = arr  # packed arrays are copied: put it back
	var grew: Array[Vector2i] = []
	var burnt_more: Array[Vector2i] = []
	for c: Vector2i in by_cell:
		var old: PackedVector3Array = _burnt.get(c, PackedVector3Array())
		if old == by_cell[c]:
			continue
		burnt_more.append(c)
		for p in old:
			if not by_cell[c].has(p):
				grew.append(c)
				break
	for c: Vector2i in _burnt:
		if not by_cell.has(c):
			grew.append(c)
	_burnt = by_cell
	for c in burnt_more:
		_filter_cell(c)
	for c in grew:
		if not _regrow.has(c):
			_regrow.append(c)
	_rescatter_regrown()


## Takes the burnt (and dug) plants out of cell `c`'s drawn buffers.
func _filter_cell(c: Vector2i) -> void:
	var origin := Vector2(c) * FloraScatter.CELL
	for tier in 2:
		for node: MultiMeshInstance3D in _cells.get(Vector3i(c.x, c.y, tier), []):
			var mm := node.multimesh
			var kept := _without_dug(mm.buffer, origin)
			if kept.size() != mm.buffer.size():
				_plant_count -= mm.instance_count - kept.size() / 12
				mm.instance_count = kept.size() / 12
				if not kept.is_empty():
					mm.buffer = kept


## Scatters again the cells where burnt plants grew back (drawn ones only;
## a cell not drawn is scattered fresh when it comes into range).
func _rescatter_regrown() -> void:
	var left: Array[Vector2i] = []
	for c in _regrow:
		for tier in 2:
			var key := Vector3i(c.x, c.y, tier)
			if not _cells.has(key) or _tasks.has(key):
				continue  # not drawn, or being scattered (shown with the burnt list of then)
			if not _start(key):
				if not left.has(c):
					left.append(c)
	_regrow = left


## Whether a plant standing at `foot` (within 0.1 m) is drawn now (tests).
func is_drawn(foot: Vector3) -> bool:
	var c := FloraScatter.cell_of(foot.x, foot.z)
	for tier in 2:
		for node: MultiMeshInstance3D in _cells.get(Vector3i(c.x, c.y, tier), []):
			if not is_instance_valid(node) or node.is_queued_for_deletion():
				continue
			var buf := node.multimesh.buffer
			for b in range(0, buf.size(), 12):
				var dx := buf[b + 3] + node.position.x - foot.x
				var dz := buf[b + 11] + node.position.z - foot.z
				if dx * dx + dz * dz < 0.01:
					return true
	return false


## Which way the plant drawn at `foot` (within 0.1 m) is turned (rad), or
## NAN when none is drawn there: its charred trunk stands as it stood.
func yaw_at(foot: Vector3) -> float:
	var c := FloraScatter.cell_of(foot.x, foot.z)
	for node: MultiMeshInstance3D in _cells.get(Vector3i(c.x, c.y, 1), []):
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var buf := node.multimesh.buffer
		for b in range(0, buf.size(), 12):
			var dx := buf[b + 3] + node.position.x - foot.x
			var dz := buf[b + 11] + node.position.z - foot.z
			if dx * dx + dz * dz < 0.01:
				return atan2(buf[b + 2], buf[b])
	return NAN


## Burnt plants not drawn (for tests).
func burnt_count() -> int:
	var n := 0
	for c: Vector2i in _burnt:
		n += (_burnt[c] as PackedVector3Array).size()
	return n


## The view distance option: near plants (not trees) are kept and drawn
## `scale` times as far.
func set_range_scale(scale: float) -> void:
	if is_equal_approx(scale, _range_scale):
		return
	_range_scale = scale
	_rescale()


func range_scale() -> float:
	return _range_scale


## The tree distance option: trees (the far tier) are kept out to `metres`
## and each drawn to its own distance times metres / FAR_RADIUS.
func set_tree_distance(metres: float) -> void:
	var scale := maxf(metres, 1.0) / FAR_RADIUS
	if is_equal_approx(scale, _tree_scale):
		return
	_tree_scale = scale
	_rescale()


## How far trees are kept (m).
func tree_distance() -> float:
	return FAR_RADIUS * _tree_scale


## The draw-distance ratio of a tier (0 near, 1 far).
func tier_scale(tier: int) -> float:
	return _tree_scale if tier == 1 else _range_scale


func _rescale() -> void:
	_set_radii()
	for key: Vector3i in _cells:
		for node: MultiMeshInstance3D in _cells[key]:
			node.visibility_range_end = node.get_meta("draw_distance", 0.0) * tier_scale(key.z)
	_focus_cell = Vector2i(1 << 30, 0)


func _set_radii() -> void:
	_radius_cells = [ceili(NEAR_RADIUS * _range_scale / FloraScatter.CELL), ceili(FAR_RADIUS * _tree_scale / FloraScatter.CELL)]


## Plants currently shown.
func plant_count() -> int:
	return _plant_count


## Shown cells, MultiMesh nodes and plants of a tier (0 near, 1 trees).
func tier_stats(tier: int) -> Dictionary:
	var st := {"cells": 0, "nodes": 0, "plants": 0}
	for key: Vector3i in _cells:
		if key.z != tier:
			continue
		st.cells += 1
		for node: MultiMeshInstance3D in _cells[key]:
			st.nodes += 1
			st.plants += node.multimesh.instance_count
	return st


## True when every cell in range is shown.
func is_settled() -> bool:
	return _queue.is_empty() and _held.is_empty() and _tasks.is_empty() and _done.is_empty()


func _exit_tree() -> void:
	for key: Vector3i in _tasks:
		WorkerThreadPool.wait_for_task_completion(_tasks[key])
	_tasks.clear()
	_queue.clear()
	_held.clear()


func _wanted(key: Vector3i) -> bool:
	# One cell of slack so cells on the edge are not dropped and remade.
	var d := Vector2i(key.x, key.y) - _focus_cell
	return maxi(absi(d.x), absi(d.y)) <= _radius_cells[key.z] + 1


func _refresh_wanted() -> void:
	for key: Vector3i in _cells.keys():
		if not _wanted(key):
			for node: MultiMeshInstance3D in _cells[key]:
				_plant_count -= node.multimesh.instance_count
				node.queue_free()
			_cells.erase(key)
	_queue.clear()
	for tier in 2:
		var r := _radius_cells[tier]
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				var key := Vector3i(_focus_cell.x + dx, _focus_cell.y + dz, tier)
				if not _cells.has(key) and not _tasks.has(key):
					_queue.append(key)
	# Nearest last, because the queue is popped from the back.
	var focus := _focus_cell
	_queue.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		return (Vector2i(a.x, a.y) - focus).length_squared() > (Vector2i(b.x, b.y) - focus).length_squared())


func _scatter_in_thread(key: Vector3i, on: Array[CastleSite], on_farms: Array[FarmSite], on_roads: Array[RoadEdge],
		on_trees: Array[AncientTreeSite]) -> void:
	var cell := Vector2i(key.x, key.y)
	var defs: Array[FloraDef] = _tiers[key.z]
	var plants := FloraScatter.scatter(shape, biomes, flora, defs, cell, on, on_farms, on_roads, on_trees)
	var origin := Vector2(cell) * FloraScatter.CELL
	var buffers := {}
	for id: StringName in plants:
		buffers[id] = _to_multimesh_buffer(plants[id], origin)
	_on_scattered.call_deferred(key, buffers)


## MultiMesh transform buffer (12 floats per plant), relative to the cell corner.
## Plants of scale 0 (on a road) are left out.
static func _to_multimesh_buffer(plants: PackedFloat32Array, origin: Vector2) -> PackedFloat32Array:
	var count := plants.size() / FloraScatter.STRIDE
	var buffer := PackedFloat32Array()
	buffer.resize(count * 12)
	var b := -12
	for i in count:
		var p := i * FloraScatter.STRIDE
		var size := plants[p + 4]
		if size <= 0.0:
			continue
		var c := cos(plants[p + 3]) * size
		var s := sin(plants[p + 3]) * size
		b += 12
		buffer[b] = c
		buffer[b + 1] = 0.0
		buffer[b + 2] = s
		buffer[b + 3] = plants[p] - origin.x
		buffer[b + 4] = 0.0
		buffer[b + 5] = size
		buffer[b + 6] = 0.0
		buffer[b + 7] = plants[p + 1]
		buffer[b + 8] = -s
		buffer[b + 9] = 0.0
		buffer[b + 10] = c
		buffer[b + 11] = plants[p + 2] - origin.y
	buffer.resize(b + 12)
	return buffer


func _on_scattered(key: Vector3i, buffers: Dictionary) -> void:
	if not _tasks.has(key):
		return
	WorkerThreadPool.wait_for_task_completion(_tasks[key])
	_tasks.erase(key)
	if is_inside_tree() and _wanted(key):
		_done.append([key, buffers])


## A terrain edit landed: drop the plants it dug away in the cells it touches.
func on_edit(op: DigOp) -> void:
	for cell in edit_log.cells_of(op):
		for tier in 2:
			for node: MultiMeshInstance3D in _cells.get(Vector3i(cell.x, cell.y, tier), []):
				var mm := node.multimesh
				var kept := _without_dug(mm.buffer, Vector2(cell) * FloraScatter.CELL)
				if kept.size() != mm.buffer.size():
					_plant_count -= mm.instance_count - kept.size() / 12
					mm.instance_count = kept.size() / 12
					if not kept.is_empty():
						mm.buffer = kept


## A MultiMesh buffer without the plants standing in dug holes.
## Also without burnt ones.
func _without_dug(buffer: PackedFloat32Array, origin: Vector2) -> PackedFloat32Array:
	var digs := edit_log != null and edit_log.size() > 0
	var gone: PackedVector3Array = _burnt.get(FloraScatter.cell_of(origin.x + 1.0, origin.y + 1.0), PackedVector3Array())
	if not digs and gone.is_empty():
		return buffer
	var kept := PackedFloat32Array()
	for b in range(0, buffer.size(), 12):
		var base := Vector3(buffer[b + 3] + origin.x, buffer[b + 7], buffer[b + 11] + origin.y)
		if digs and edit_log.is_dug(base, -DUG_MARGIN):
			continue
		if not gone.is_empty() and _is_burnt(base, gone):
			continue
		kept.append_array(buffer.slice(b, b + 12))
	return kept


static func _is_burnt(base: Vector3, gone: PackedVector3Array) -> bool:
	for p in gone:
		var dx := p.x - base.x
		var dz := p.z - base.z
		if dx * dx + dz * dz < 0.01:
			return true
	return false


func _show(key: Vector3i, buffers: Dictionary) -> void:
	for node: MultiMeshInstance3D in _cells.get(key, []):
		# Scattered again (burnt plants changed): the new nodes replace these.
		_plant_count -= node.multimesh.instance_count
		node.queue_free()
	var nodes: Array = []
	var origin := Vector2(key.x, key.y) * FloraScatter.CELL
	for id: StringName in buffers:
		var def := flora.get_by_id(id)
		var buffer: PackedFloat32Array = _without_dug(buffers[id], origin)
		if buffer.is_empty():
			continue
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = _meshes[id]
		multimesh.instance_count = buffer.size() / 12
		multimesh.buffer = buffer
		var node := MultiMeshInstance3D.new()
		node.multimesh = multimesh
		node.material_override = _materials[1 if FloraMeshes.is_two_sided(def.kind) else 0]
		node.position = Vector3(key.x * FloraScatter.CELL, 0.0, key.y * FloraScatter.CELL)
		node.set_meta("draw_distance", def.draw_distance)
		node.visibility_range_end = def.draw_distance * tier_scale(key.z)
		node.visibility_range_end_margin = 16.0
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if def.casts_shadow \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		nodes.append(node)
		_plant_count += multimesh.instance_count
	_cells[key] = nodes

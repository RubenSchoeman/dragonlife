class_name FloraLayer
extends Node3D
## Draws flora around a focus point (client only). Cells are scattered on
## worker threads and shown as one MultiMesh per cell and flora type.
## Two tiers: far types (trees) are kept out to FAR_RADIUS, near types to
## NEAR_RADIUS. See docs/design/world.md, "Flora".
##
## Every MultiMesh is a draw call, so trees further off are joined: a block of
## GROUP x GROUP cells becomes one MultiMesh per kind. Nearer than JOIN_FROM
## they stay by cell, so what is behind the camera is not drawn.
##
## Trees have leaves out to the leaf distance, in levels of detail
## (FloraLeaves); a cell or block that comes to need another level is drawn
## again from its buffers. See docs/design/trees.md, "Leaves".

const FLORA_ONE_SIDED := preload("res://src/world/shaders/flora_one_sided.gdshader")
const FLORA_TWO_SIDED := preload("res://src/world/shaders/flora_two_sided.gdshader")
const FAR_RADIUS := 640.0
const NEAR_RADIUS := 192.0
const MAX_TASKS := 8
const MAX_CELLS_SHOWN_PER_FRAME := 2
## A plant goes when its base is this close to a dug hole (m).
const DUG_MARGIN := 0.3
## No more cells are started in a frame that spent this long on it (µs): the
## first cell in new land works out the castles, farms and roads near it, one
## at a time (FloraScatter.prepare_routes).
const START_BUDGET_USEC := 1000
## Side of a block of joined tree cells, in cells.
const GROUP := 4
## A block whose nearest cell is this many cells off is joined; it is taken
## apart again JOIN_SLACK cells nearer (no flipping at the border).
const JOIN_FROM := 6
const JOIN_SLACK := 1
## A joined block is made again only when no cell of it arrived for this long
## (ms), so that a block loading in is not made sixteen times over.
const JOIN_WAIT_MS := 250
const TREE := preload("res://src/world/shaders/flora_tree.gdshader")
const LEAVES := preload("res://src/world/shaders/flora_leaves.gdshader")
## Cells drawn again in one frame because their level of detail changed.
const MAX_RELEVEL_PER_FRAME := 2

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
var _tree_meshes := {}  # flora id -> Array[ArrayMesh], one per FloraLeaves level
var _tree_materials: Array[ShaderMaterial] = []  # [bare shape, leaves]
## Trees less than this far off (m) have leaves (the leaf distance option).
var _leaf_distance := float(GameOptions.BASE_LEAF_DISTANCE)
## The level each tree cell drawn by cell, and each joined block, wears.
var _cell_levels := {}
var _block_levels := {}
## Tree cells to draw again at another level (a set).
var _relevel := {}
var _wind: WindField
var _time := 0.0
var _tiers: Array = []  # [near defs, far defs]
var _radius_cells: Array[int] = []
var _cells := {}  # Vector3i(cell x, cell z, tier) -> Array of MultiMeshInstance3D (empty in a joined block)
## The plants of each shown cell: same key -> {flora id -> MultiMesh buffer},
## relative to _origin(key).
var _buffers := {}
## Joined blocks: Vector2i(block) -> Array of MultiMeshInstance3D.
var _groups := {}
## Tree blocks drawn by cell (a set).
var _apart := {}
## Joined blocks to make (again): block -> the time (ms) from which to do it.
var _stale := {}
var _tasks := {}  # same key -> WorkerThreadPool task id
var _queue: Array[Vector3i] = []
var _held: Array[Vector3i] = []  # waiting for roads to be routed
var _done: Array = []  # [key, {flora id -> multimesh buffer}] waiting to be shown
var _focus_cell := Vector2i(1 << 30, 0)
## The cell list being worked out on a worker thread (-1: none), and its result.
var _list_task := -1
var _listed := {}
## The focus or the radii changed since the last list was started.
var _list_stale := false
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
	for shader: Shader in [TREE, LEAVES]:
		var material := ShaderMaterial.new()
		material.shader = shader
		_tree_materials.append(material)
	_wind = WindField.new(shape.world_seed)
	var trees_with_leaves: Array[FloraDef] = []
	for def in flora.all():
		if FloraLeaves.has_leaves(def):
			trees_with_leaves.append(def)
		else:
			_meshes[def.id] = FloraMeshes.build(def)
	_build_trees(trees_with_leaves)


## Every tree's mesh at every level, worked out on the worker threads.
func _build_trees(defs: Array[FloraDef]) -> void:
	if defs.is_empty():
		return
	var surfaces := []
	surfaces.resize(defs.size() * FloraLeaves.LEVELS)
	var task := WorkerThreadPool.add_group_task(func(i: int) -> void:
		surfaces[i] = FloraLeaves.arrays(defs[i / FloraLeaves.LEVELS], i % FloraLeaves.LEVELS), surfaces.size(), -1, true, "tree meshes")
	WorkerThreadPool.wait_for_group_task_completion(task)
	for i in defs.size():
		var levels: Array[ArrayMesh] = []
		for level in FloraLeaves.LEVELS:
			levels.append(FloraLeaves.mesh(surfaces[i * FloraLeaves.LEVELS + level]))
		_tree_meshes[defs[i].id] = levels


## Call every frame with the camera position.
func update_focus(pos: Vector3) -> void:
	var cell := FloraScatter.cell_of(pos.x, pos.z)
	if cell != _focus_cell:
		_focus_cell = cell
		_list_stale = true
		var t := Time.get_ticks_usec()
		_refresh_groups()
		_refresh_levels()
		PerfStats.since(&"flora_groups", t)
	var t_list := Time.get_ticks_usec()
	_update_list()
	PerfStats.since(&"flora_wanted", t_list)
	if not _held.is_empty() and Engine.get_process_frames() % 8 == 0:
		var held := _held
		_held = []
		for key in held:
			if _wanted(key):
				_queue.append(key)  # popped next
	var t_start := Time.get_ticks_usec()
	# With nothing shown yet the first cells come first, whatever they take.
	var budget := START_BUDGET_USEC if not _cells.is_empty() else 1 << 30
	while not _queue.is_empty() and _tasks.size() < MAX_TASKS and Time.get_ticks_usec() - t_start < budget:
		var key: Vector3i = _queue.pop_back()
		if _wanted(key) and not _cells.has(key) and not _tasks.has(key):
			if not FloraScatter.prepare_routes(roads, Vector2i(key.x, key.y)):
				_queue.append(key)  # the next piece: now, or next frame
			elif not _start(key):
				_held.append(key)
	if not _regrow.is_empty() and Engine.get_process_frames() % 8 == 0:
		_rescatter_regrown()
	PerfStats.since(&"flora_start", t_start)
	var t_show := Time.get_ticks_usec()
	for i in mini(_done.size(), MAX_CELLS_SHOWN_PER_FRAME):
		var item: Array = _done.pop_front()
		_show(item[0], item[1])
	PerfStats.since(&"flora_show", t_show)
	var t_join := Time.get_ticks_usec()
	_update_groups()
	PerfStats.since(&"flora_join", t_join)
	var t_level := Time.get_ticks_usec()
	_update_levels()
	PerfStats.since(&"flora_level", t_level)
	_time += get_process_delta_time()
	var wind := _wind.at(_time)
	for material in _tree_materials:
		material.set_shader_parameter(&"wind", wind)
		material.set_shader_parameter(&"wind_time", _time)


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


## Takes the burnt and dug plants out of cell `c`'s drawn buffers.
func _filter_cell(c: Vector2i) -> void:
	for tier in 2:
		var key := Vector3i(c.x, c.y, tier)
		var buffers: Dictionary = _buffers.get(key, {})
		var changed := false
		for id: StringName in buffers:
			var old: PackedFloat32Array = buffers[id]
			var kept := _without_dug(old, _origin(key), c)
			if kept.size() != old.size():
				_plant_count -= (old.size() - kept.size()) / 12
				buffers[id] = kept
				changed = true
		if changed:
			_draw_cell(key)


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
	return not is_nan(_yaw_in(foot, 0)) or not is_nan(_yaw_in(foot, 1))


## Which way the plant drawn at `foot` (within 0.1 m) is turned (rad), or
## NAN when none is drawn there: its charred trunk stands as it stood.
func yaw_at(foot: Vector3) -> float:
	return _yaw_in(foot, 1)


func _yaw_in(foot: Vector3, tier: int) -> float:
	var c := FloraScatter.cell_of(foot.x, foot.z)
	var key := Vector3i(c.x, c.y, tier)
	var origin := _origin(key)
	var buffers: Dictionary = _buffers.get(key, {})
	for id: StringName in buffers:
		var buf: PackedFloat32Array = buffers[id]
		for b in range(0, buf.size(), 12):
			var dx := buf[b + 3] + origin.x - foot.x
			var dz := buf[b + 11] + origin.y - foot.z
			if dx * dx + dz * dz < 0.01:
				return atan2(buf[b + 2], buf[b])
	return NAN


## The FloraLeaves level the trees standing at `pos` are drawn at, -1 when that
## cell is not drawn (tests).
func level_at(pos: Vector3) -> int:
	var c := FloraScatter.cell_of(pos.x, pos.z)
	var key := Vector3i(c.x, c.y, 1)
	return int(_cell_levels.get(key, _block_levels.get(_block_of(key), -1)))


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


## The leaf distance option: trees less than `metres` off have leaves, those
## further off are the bare shape in the same colours (0: none has leaves).
func set_leaf_distance(metres: float) -> void:
	if is_equal_approx(metres, _leaf_distance):
		return
	_leaf_distance = metres
	_focus_cell = Vector2i(1 << 30, 0)  # looked at anew with the next focus


func leaf_distance() -> float:
	return _leaf_distance


## The draw-distance ratio of a tier (0 near, 1 far).
func tier_scale(tier: int) -> float:
	return _tree_scale if tier == 1 else _range_scale


func _rescale() -> void:
	_set_radii()
	for key: Vector3i in _cells:
		for node: MultiMeshInstance3D in _cells[key]:
			node.visibility_range_end = node.get_meta("draw_distance", 0.0) * tier_scale(key.z)
	for block: Vector2i in _groups:
		for node: MultiMeshInstance3D in _groups[block]:
			node.visibility_range_end = node.get_meta("draw_distance", 0.0) * tier_scale(1)
	_focus_cell = Vector2i(1 << 30, 0)


func _set_radii() -> void:
	_radius_cells = [ceili(NEAR_RADIUS * _range_scale / FloraScatter.CELL), ceili(FAR_RADIUS * _tree_scale / FloraScatter.CELL)]


## Plants currently shown.
func plant_count() -> int:
	return _plant_count


## Shown cells, MultiMesh nodes and plants of a tier (0 near, 1 trees), and
## how many of its blocks are joined.
func tier_stats(tier: int) -> Dictionary:
	var st := {"cells": 0, "nodes": 0, "plants": 0, "joined": _groups.size() if tier == 1 else 0,
			"levels": [0, 0, 0, 0, 0]}  # cells wearing each FloraLeaves level
	for key: Vector3i in _cells:
		if key.z != tier:
			continue
		st.cells += 1
		st.nodes += (_cells[key] as Array).size()
		st.plants += _plants_in(key)
		if tier == 1:
			st.levels[int(_cell_levels[key] if _cell_levels.has(key) else _block_levels.get(_block_of(key), FloraLeaves.SIMPLE))] += 1
	if tier == 1:
		for block: Vector2i in _groups:
			st.nodes += (_groups[block] as Array).size()
	return st


func _plants_in(key: Vector3i) -> int:
	var n := 0
	var buffers: Dictionary = _buffers.get(key, {})
	for id: StringName in buffers:
		n += (buffers[id] as PackedFloat32Array).size() / 12
	return n


## True when every cell in range is shown.
func is_settled() -> bool:
	return not _list_stale and _list_task == -1 and _queue.is_empty() and _held.is_empty() and _tasks.is_empty() and _done.is_empty() and _stale.is_empty() and _relevel.is_empty()


func _exit_tree() -> void:
	if _list_task != -1:
		WorkerThreadPool.wait_for_task_completion(_list_task)
		_list_task = -1
	for key: Vector3i in _tasks:
		WorkerThreadPool.wait_for_task_completion(_tasks[key])
	_tasks.clear()
	_queue.clear()
	_held.clear()


func _wanted(key: Vector3i) -> bool:
	return _in_range(key, _focus_cell, _radius_cells)


static func _in_range(key: Vector3i, focus: Vector2i, radii: Array[int]) -> bool:
	# One cell of slack so cells on the edge are not dropped and remade.
	return maxi(absi(key.x - focus.x), absi(key.y - focus.y)) <= radii[key.z] + 1


## Takes a finished cell list and starts the next one when it no longer fits.
## Made on a worker thread: at 3072 m it looks at 9,400 cells (8-12 ms).
func _update_list() -> void:
	if _list_task != -1 and WorkerThreadPool.is_task_completed(_list_task):
		WorkerThreadPool.wait_for_task_completion(_list_task)
		_list_task = -1
		_take_list(_listed)
		_listed = {}
	if _list_task == -1 and _list_stale:
		_list_stale = false
		var have := _cells.keys()
		var busy := _tasks.keys()
		for item: Array in _done:
			busy.append(item[0])
		var focus := _focus_cell
		var radii := _radius_cells.duplicate()
		_list_task = WorkerThreadPool.add_task(func() -> void: _listed = list_cells(have, busy, focus, radii), true, "flora cells")


## What to do about the cells round `focus` (pure, safe on a worker thread).
## `have`: the keys of the shown cells; `busy`: of those on their way;
## `radii`: per tier, in cells. Gives {drop: shown cells out of range, queue:
## cells to scatter, nearest last}.
static func list_cells(have: Array, busy: Array, focus: Vector2i, radii: Array[int]) -> Dictionary:
	var known := {}
	var drop: Array[Vector3i] = []
	for key: Vector3i in have:
		known[key] = true
		if not _in_range(key, focus, radii):
			drop.append(key)
	for key: Vector3i in busy:
		known[key] = true
	var queue: Array[Vector3i] = []
	for tier in radii.size():
		var r := radii[tier]
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				var key := Vector3i(focus.x + dx, focus.y + dz, tier)
				if not known.has(key):
					queue.append(key)
	# Nearest last, because the queue is popped from the back.
	queue.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		return (Vector2i(a.x, a.y) - focus).length_squared() > (Vector2i(b.x, b.y) - focus).length_squared())
	return {"drop": drop, "queue": queue}


## Uses a cell list. The focus may have moved on since it was started, so
## what is dropped is checked again (as what is queued is when popped).
func _take_list(listed: Dictionary) -> void:
	for key: Vector3i in listed["drop"]:
		if _wanted(key) or not _cells.has(key):
			continue
		_plant_count -= _plants_in(key)
		_free_nodes(_cells[key])
		_cells.erase(key)
		_buffers.erase(key)
		_cell_levels.erase(key)
		_relevel.erase(key)
		if key.z == 1 and _groups.has(_block_of(key)):
			_stale[_block_of(key)] = Time.get_ticks_msec() + JOIN_WAIT_MS
	_queue = listed["queue"]


func _scatter_in_thread(key: Vector3i, on: Array[CastleSite], on_farms: Array[FarmSite], on_roads: Array[RoadEdge],
		on_trees: Array[AncientTreeSite]) -> void:
	var cell := Vector2i(key.x, key.y)
	var defs: Array[FloraDef] = _tiers[key.z]
	var plants := FloraScatter.scatter(shape, biomes, flora, defs, cell, on, on_farms, on_roads, on_trees)
	var origin := _origin(key)
	var buffers := {}
	for id: StringName in plants:
		buffers[id] = _to_multimesh_buffer(plants[id], origin)
	_on_scattered.call_deferred(key, buffers)


## MultiMesh transform buffer (12 floats per plant), relative to `origin`.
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
		_filter_cell(cell)


## A MultiMesh buffer without the plants standing in dug holes.
## Also without `cell`'s burnt ones.
func _without_dug(buffer: PackedFloat32Array, origin: Vector2, cell: Vector2i) -> PackedFloat32Array:
	var digs := edit_log != null and edit_log.size() > 0
	var gone: PackedVector3Array = _burnt.get(cell, PackedVector3Array())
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


## What the buffers of cell `key` are relative to: trees to the corner of
## their block (so joining cells is only appending), the rest to the cell's.
static func _origin(key: Vector3i) -> Vector2:
	if key.z == 1:
		return Vector2(_block_of(key) * GROUP) * FloraScatter.CELL
	return Vector2(key.x, key.y) * FloraScatter.CELL


static func _block_of(key: Vector3i) -> Vector2i:
	return Vector2i(floori(key.x / float(GROUP)), floori(key.y / float(GROUP)))


## How many cells `focus` is from the nearest cell of `block`.
static func _block_distance(block: Vector2i, focus: Vector2i) -> int:
	var lo := block * GROUP
	var hi := lo + Vector2i(GROUP - 1, GROUP - 1)
	return maxi(maxi(lo.x - focus.x, focus.x - hi.x), maxi(maxi(lo.y - focus.y, focus.y - hi.y), 0))


func _show(key: Vector3i, buffers: Dictionary) -> void:
	# Scattered again (burnt plants changed): the new ones replace the old.
	_plant_count -= _plants_in(key)
	var kept := {}
	for id: StringName in buffers:
		var buffer := _without_dug(buffers[id], _origin(key), Vector2i(key.x, key.y))
		if not buffer.is_empty():
			kept[id] = buffer
	_buffers[key] = kept
	_plant_count += _plants_in(key)
	if key.z == 1 and not _groups.has(_block_of(key)) and _block_distance(_block_of(key), _focus_cell) >= JOIN_FROM:
		_groups[_block_of(key)] = []
	_draw_cell(key, JOIN_WAIT_MS)


## Draws cell `key` as its buffers are now: its own nodes, or its joined block
## made again in `wait_ms`.
func _draw_cell(key: Vector3i, wait_ms := 0) -> void:
	_free_nodes(_cells.get(key, []))
	_cells[key] = []
	_relevel.erase(key)
	if key.z == 1 and _groups.has(_block_of(key)):
		_stale[_block_of(key)] = Time.get_ticks_msec() + wait_ms
	else:
		if key.z == 1:
			_cell_levels[key] = _level_for(_cell_distance(key), int(_cell_levels.get(key, -1)))
		_cells[key] = _nodes_for(_buffers[key], key.z, _origin(key), int(_cell_levels.get(key, 0)))
		if key.z == 1:
			_apart[_block_of(key)] = true


## Joins the blocks that are far enough and takes apart those come near, at
## most one a frame. A block changes over within one frame, so its trees never
## blink.
func _update_groups() -> void:
	var now := Time.get_ticks_msec()
	for block: Vector2i in _stale:
		if now >= int(_stale[block]):
			_stale.erase(block)
			_join(block)
			break


## Marks the blocks that must be joined or taken apart now that the focus is
## in another cell.
func _refresh_groups() -> void:
	for block: Vector2i in _groups:
		if _block_distance(block, _focus_cell) < JOIN_FROM - JOIN_SLACK:
			_stale[block] = 0
	for block: Vector2i in _apart:
		if _block_distance(block, _focus_cell) >= JOIN_FROM:
			_stale[block] = 0


func _cell_distance(key: Vector3i) -> int:
	return maxi(absi(key.x - _focus_cell.x), absi(key.y - _focus_cell.y))


## The level for trees `cells` cells off (they may be all but one cell nearer).
## One that wears `now` keeps it a cell longer before it gets a coarser one,
## so nothing flips to and fro at a border.
func _level_for(cells: int, now: int = -1) -> int:
	var leafy := INF if _leaf_distance >= tree_distance() else _leaf_distance
	var level := FloraLeaves.level_at(maxi(cells - 1, 0) * FloraScatter.CELL, leafy)
	if now >= 0 and now < level:
		return maxi(now, FloraLeaves.level_at(maxi(cells - 2, 0) * FloraScatter.CELL, leafy))
	return level


## Marks what must change its level of detail now that the focus is in another
## cell or the leaf distance is another.
func _refresh_levels() -> void:
	# Looked up, not worked out, for the hundreds that stay as they are.
	var by_cells := PackedInt32Array()
	for cells in _radius_cells[1] + GROUP + 2:
		by_cells.append(_level_for(cells))
	for key: Vector3i in _cell_levels:
		var level: int = _cell_levels[key]
		var off := _cell_distance(key)
		if (off >= by_cells.size() or by_cells[off] != level) and _level_for(off, level) != level:
			_relevel[key] = true
		else:
			_relevel.erase(key)
	for block: Vector2i in _block_levels:
		var level: int = _block_levels[block]
		var off := _block_distance(block, _focus_cell)
		if (off >= by_cells.size() or by_cells[off] != level) and not _stale.has(block) and _level_for(off, level) != level:
			_stale[block] = 0


## Draws a few of the marked cells again, each within one frame.
func _update_levels() -> void:
	for i in MAX_RELEVEL_PER_FRAME:
		if _relevel.is_empty():
			return
		_draw_cell(_relevel.keys()[0])


## Draws `block` the way its distance asks for: joined, or by cell.
func _join(block: Vector2i) -> void:
	var near := _block_distance(block, _focus_cell) < (JOIN_FROM - JOIN_SLACK if _groups.has(block) else JOIN_FROM)
	_free_nodes(_groups.get(block, []))
	_groups.erase(block)
	_apart.erase(block)
	var worn := int(_block_levels.get(block, -1))
	_block_levels.erase(block)
	var joined := {}
	var any := false
	for dx in GROUP:
		for dz in GROUP:
			var key := Vector3i(block.x * GROUP + dx, block.y * GROUP + dz, 1)
			if not _cells.has(key):
				continue
			any = true
			_free_nodes(_cells[key])
			_cells[key] = []
			_relevel.erase(key)
			if near:
				_draw_cell(key)
				continue
			_cell_levels.erase(key)
			var buffers: Dictionary = _buffers[key]
			for id: StringName in buffers:
				var all: PackedFloat32Array = joined.get(id, PackedFloat32Array())
				all.append_array(buffers[id])
				joined[id] = all  # packed arrays are copied: put it back
	if any and near:
		_apart[block] = true
	elif any:
		_block_levels[block] = _level_for(_block_distance(block, _focus_cell), worn)
		_groups[block] = _nodes_for(joined, 1, Vector2(block * GROUP) * FloraScatter.CELL, _block_levels[block])


func _free_nodes(nodes: Array) -> void:
	for node: MultiMeshInstance3D in nodes:
		node.queue_free()


## One MultiMesh node per kind of plant in `buffers`; trees at `level`.
func _nodes_for(buffers: Dictionary, tier: int, origin: Vector2, level: int = 0) -> Array:
	var nodes: Array = []
	for id: StringName in buffers:
		var buffer: PackedFloat32Array = buffers[id]
		if buffer.is_empty():
			continue
		var def := flora.get_by_id(id)
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = _tree_meshes[id][level] if _tree_meshes.has(id) else _meshes[id]
		multimesh.instance_count = buffer.size() / 12
		multimesh.buffer = buffer
		var node := MultiMeshInstance3D.new()
		node.multimesh = multimesh
		var two_sided := FloraMeshes.is_two_sided(def.kind)
		if _tree_meshes.has(id):
			node.material_override = _tree_materials[1 if two_sided or level != FloraLeaves.SIMPLE else 0]
		else:
			node.material_override = _materials[1 if two_sided else 0]
		node.position = Vector3(origin.x, 0.0, origin.y)
		node.set_meta("draw_distance", def.draw_distance)
		node.visibility_range_end = def.draw_distance * tier_scale(tier)
		node.visibility_range_end_margin = 16.0
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if def.casts_shadow \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		nodes.append(node)
	return nodes

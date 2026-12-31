extends GutTest
## FloraLayer joins far tree cells into blocks: fewer MultiMeshes, the very
## same trees in the same places.

const CELLS := 12

var layer: FloraLayer


func before_each() -> void:
	var biomes := BiomeSet.load_content()
	layer = FloraLayer.new(TerrainShape.new(1), biomes, FloraSet.load_content(biomes))
	add_child_autofree(layer)


## One pine in the middle of each of CELLS x CELLS cells from the origin.
func _fill(focus: Vector2i) -> void:
	layer._focus_cell = focus
	for x in CELLS:
		for z in CELLS:
			var key := Vector3i(x, z, 1)
			var at := _tree(x, z) - Vector3(FloraLayer._origin(key).x, 0.0, FloraLayer._origin(key).y)
			layer._show(key, {&"pine": PackedFloat32Array([1, 0, 0, at.x, 0, 1, 0, at.y, 0, 0, 1, at.z])})
	_work_off()


func _tree(x: int, z: int) -> Vector3:
	return Vector3((x + 0.5) * FloraScatter.CELL, 5.0, (z + 0.5) * FloraScatter.CELL)


func _work_off() -> void:
	for i in 200:
		for block: Vector2i in layer._stale:
			layer._stale[block] = 0
		layer._update_groups()


## Every drawn tree's foot, from the nodes themselves, in order.
func _drawn() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for node in layer.get_children():
		if node.is_queued_for_deletion():
			continue
		var mmi := node as MultiMeshInstance3D
		var buf := mmi.multimesh.buffer
		for b in range(0, buf.size(), 12):
			out.append(Vector3(buf[b + 3], buf[b + 7], buf[b + 11]) + mmi.position)
	out.sort()
	return out


func _all_but(gone: Array[Vector3]) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for x in CELLS:
		for z in CELLS:
			if not gone.has(_tree(x, z)):
				out.append(_tree(x, z))
	out.sort()
	return out


func test_far_cells_join_and_draw_the_same_trees() -> void:
	_fill(Vector2i(0, 0))
	var st := layer.tier_stats(1)
	assert_eq(st.plants, CELLS * CELLS)
	assert_eq(layer.plant_count(), CELLS * CELLS)
	assert_eq(st.joined, 5, "the blocks 8 cells off are joined, the four near ones not")
	assert_eq(st.nodes, 4 * 16 + 5)
	assert_eq(_drawn(), _all_but([]))


func test_blocks_change_over_as_the_viewer_moves() -> void:
	_fill(Vector2i(0, 0))
	layer._focus_cell = Vector2i(11, 11)
	layer._refresh_groups()
	_work_off()
	assert_true(layer._apart.has(Vector2i(2, 2)), "near now: by cell")
	assert_true(layer._groups.has(Vector2i(0, 0)), "far now: joined")
	assert_eq(layer.tier_stats(1).joined, 5)
	assert_eq(_drawn(), _all_but([]), "no tree lost or doubled")


func test_burnt_trees_go_from_near_cells_and_joined_blocks() -> void:
	_fill(Vector2i(0, 0))
	var near := _tree(1, 1)
	var far := _tree(10, 10)
	assert_true(layer.is_drawn(near) and layer.is_drawn(far))
	layer.set_burnt(PackedVector3Array([near, far]))
	_work_off()
	assert_false(layer.is_drawn(near) or layer.is_drawn(far))
	assert_eq(_drawn(), _all_but([near, far]))
	assert_eq(layer.plant_count(), CELLS * CELLS - 2)


func test_cells_out_of_range_leave_their_block() -> void:
	_fill(Vector2i(0, 0))
	layer._radius_cells = [1, 8]  # one cell of slack: cells 0..9 stay
	layer._take_list(FloraLayer.list_cells(layer._cells.keys(), [], layer._focus_cell, layer._radius_cells))
	layer._refresh_groups()
	_work_off()
	var gone: Array[Vector3] = []
	for x in CELLS:
		for z in CELLS:
			if x > 9 or z > 9:
				gone.append(_tree(x, z))
	assert_eq(_drawn(), _all_but(gone))
	assert_eq(layer.plant_count(), 100)


## The cell list (worked out on a worker thread): what is missing in range,
## nearest last; what is shown out of range is dropped, with a cell of slack.
func test_list_cells() -> void:
	var have := [Vector3i(0, 0, 1), Vector3i(4, 0, 1), Vector3i(5, 0, 1), Vector3i(2, 0, 0), Vector3i(3, 0, 0)]
	var busy := [Vector3i(1, 0, 1)]
	var out := FloraLayer.list_cells(have, busy, Vector2i(0, 0), [1, 3])
	assert_eq(out["drop"], [Vector3i(5, 0, 1), Vector3i(3, 0, 0)] as Array[Vector3i])
	var queue: Array[Vector3i] = out["queue"]
	assert_eq(queue.size(), 9 + 49 - 2, "both tiers, but not what is shown or on its way")
	assert_false(queue.has(Vector3i(0, 0, 1)) or queue.has(Vector3i(1, 0, 1)))
	assert_eq(queue.back(), Vector3i(0, 0, 0), "nearest last")
	for i in range(1, queue.size()):
		assert_true(_off_centre(queue[i - 1]) >= _off_centre(queue[i]), "in order of distance")


func _off_centre(key: Vector3i) -> int:
	return key.x * key.x + key.y * key.y


## A list started before the viewer turned back drops nothing that is wanted.
func test_an_old_list_keeps_wanted_cells() -> void:
	_fill(Vector2i(0, 0))
	layer._radius_cells = [1, 11]
	var old := FloraLayer.list_cells(layer._cells.keys(), [], Vector2i(40, 40), layer._radius_cells)
	assert_eq(old["drop"].size(), CELLS * CELLS)
	layer._take_list(old)
	assert_eq(_drawn(), _all_but([]))


## Through update_focus: the list comes a little later, and the layer is not
## settled until then.
func test_the_list_is_made_off_the_main_thread() -> void:
	layer._radius_cells = [0, 1]
	layer.update_focus(Vector3(32.0, 0.0, 32.0))
	assert_false(layer.is_settled())
	var t0 := Time.get_ticks_msec()
	while not layer.is_settled() and Time.get_ticks_msec() - t0 < 10000:
		await wait_process_frames(1)
		layer.update_focus(Vector3(32.0, 0.0, 32.0))
	assert_true(layer.is_settled())
	assert_eq(layer._cells.size(), 1 + 9, "every cell in range, once")
	layer.update_focus(Vector3(32.0 + 64.0 * 10, 0.0, 32.0))
	t0 = Time.get_ticks_msec()
	while not layer.is_settled() and Time.get_ticks_msec() - t0 < 10000:
		await wait_process_frames(1)
		layer.update_focus(Vector3(32.0 + 64.0 * 10, 0.0, 32.0))
	assert_eq(layer._cells.size(), 1 + 9, "the old ones are gone")
	assert_true(layer._cells.has(Vector3i(10, 0, 1)))


func _level_of_nodes(nodes: Array) -> int:
	var mesh := (nodes[0] as MultiMeshInstance3D).multimesh.mesh as ArrayMesh
	return (layer._tree_meshes[&"pine"] as Array).find(mesh)


## Trees wear finer leaves the nearer they are, bare shapes past the leaf
## distance, and are drawn again at the right level as the viewer moves.
func test_levels_of_detail_follow_the_viewer() -> void:
	layer.set_leaf_distance(500.0)
	_fill(Vector2i(0, 0))
	assert_eq(_level_of_nodes(layer._cells[Vector3i(1, 1, 1)]), FloraLeaves.CLOSE)
	assert_eq(_level_of_nodes(layer._cells[Vector3i(3, 0, 1)]), FloraLeaves.FULL)
	assert_eq(_level_of_nodes(layer._cells[Vector3i(7, 0, 1)]), FloraLeaves.THIN)
	assert_eq(_level_of_nodes(layer._groups[Vector2i(2, 0)]), FloraLeaves.THIN, "8 cells: some of it is nearer than 500 m")
	layer._focus_cell = Vector2i(-4, 0)
	layer._refresh_groups()
	layer._refresh_levels()
	_work_off()
	for i in 200:
		layer._update_levels()
	assert_eq(_level_of_nodes(layer._groups[Vector2i(2, 0)]), FloraLeaves.SIMPLE, "12 cells off now")
	assert_eq(_level_of_nodes(layer._cells[Vector3i(1, 1, 1)]), FloraLeaves.FULL)
	assert_true(layer._relevel.is_empty() and layer._stale.is_empty())
	assert_eq(_drawn(), _all_but([]), "the same trees all along")


func test_a_level_is_kept_a_cell_longer() -> void:
	layer.set_leaf_distance(500.0)
	assert_eq(layer._level_for(2), FloraLeaves.FULL)
	assert_eq(layer._level_for(2, FloraLeaves.CLOSE), FloraLeaves.CLOSE, "not dropped at once")
	assert_eq(layer._level_for(3, FloraLeaves.CLOSE), FloraLeaves.FULL)
	assert_eq(layer._level_for(1, FloraLeaves.FULL), FloraLeaves.CLOSE, "but a finer one comes at once")


func test_leaf_distance_none_and_all() -> void:
	layer.set_leaf_distance(0.0)
	assert_eq(layer._level_for(0), FloraLeaves.SIMPLE)
	layer.set_leaf_distance(layer.tree_distance())
	assert_eq(layer._level_for(1000), FloraLeaves.SPARSE, "every tree drawn has leaves")

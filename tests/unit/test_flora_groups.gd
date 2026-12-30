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
	layer._refresh_wanted()
	layer._refresh_groups()
	_work_off()
	var gone: Array[Vector3] = []
	for x in CELLS:
		for z in CELLS:
			if x > 9 or z > 9:
				gone.append(_tree(x, z))
	assert_eq(_drawn(), _all_but(gone))
	assert_eq(layer.plant_count(), 100)

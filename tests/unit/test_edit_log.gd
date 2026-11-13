extends GutTest


func test_ops_are_pending_until_applied() -> void:
	var log := EditLog.new()
	var a := log.add(DigOp.remove_sphere(Vector3(10, 0, 10), 2.0))
	var b := log.add(DigOp.remove_sphere(Vector3(500, 0, 10), 2.0))
	assert_eq([a, b], [0, 1])
	assert_eq(log.pending_count, 2)
	assert_eq(log.pending_in(Vector2i(0, 0)), [0])
	assert_eq(log.pending_in(EditLog.cell_of(500, 10)), [1])
	log.mark_applied(a)
	log.mark_applied(a)
	assert_eq(log.pending_count, 1, "marking twice counts once")
	assert_false(log.is_pending(a))
	assert_true(log.is_pending(b))


func test_pending_near() -> void:
	var log := EditLog.new()
	var i := log.add(DigOp.remove_sphere(Vector3(63, 5, 0), 2.0))
	assert_true(log.has_pending_near(Vector3(66, 5, 0), 2.0), "across a cell border")
	assert_false(log.has_pending_near(Vector3(100, 5, 0), 2.0))
	log.mark_applied(i)
	assert_false(log.has_pending_near(Vector3(66, 5, 0), 2.0))


func test_is_dug_across_cells() -> void:
	var log := EditLog.new()
	log.add(DigOp.remove_sphere(Vector3(63, 5, 0), 3.0))
	assert_true(log.is_dug(Vector3(65, 5, 0)), "a sphere over a cell border counts in both cells")
	assert_true(log.is_dug(Vector3(61, 5, 0)))
	assert_false(log.is_dug(Vector3(63, 9, 0)))
	assert_false(log.is_dug(Vector3(65, 5, 0), 1.5), "margin shrinks the sphere")


func test_pack_range_round_trip() -> void:
	var log := EditLog.new()
	for i in 5:
		log.add(DigOp.remove_sphere(Vector3(i, i * 2, -i), 1.0 + i))
	var ops := EditLog.unpack_all(log.pack_range(1, 4))
	assert_eq(ops.size(), 3)
	assert_eq(ops[0].center, log.ops[1].center)
	assert_almost_eq(ops[2].radius, log.ops[3].radius, 0.0001)
	assert_eq(log.pack_range(3, 99).size(), 2 * DigOp.SIZE, "range is clipped to the log")


func test_flora_over_holes_is_dropped() -> void:
	var biomes := BiomeSet.load_content()
	var layer := FloraLayer.new(TerrainShape.new(1), biomes, FloraSet.load_content(biomes))
	var log := EditLog.new()
	layer.edit_log = log
	var buffer := PackedFloat32Array()
	for base: Vector3 in [Vector3(10, 5, 10), Vector3(40, 5, 40)]:
		buffer.append_array([1, 0, 0, base.x - 64.0, 0, 1, 0, base.y, 0, 0, 1, base.z - 128.0])
	var origin := Vector2(64, 128)
	assert_eq(layer._without_dug(buffer, origin).size(), 24, "nothing dug yet")
	log.add(DigOp.remove_sphere(Vector3(10, 6, 10), 1.8))
	var kept := layer._without_dug(buffer, origin)
	assert_eq(kept.size(), 12, "the plant in the hole goes")
	assert_almost_eq(kept[3] + 64.0, 40.0, 0.001, "the other one stays")
	layer.free()


func test_carve_digs_spheres_out_of_any_value() -> void:
	var log := EditLog.new()
	log.add(DigOp.remove_sphere(Vector3(10, 0, 10), 2.0))
	assert_eq(log.carve(Vector3(10, 0, 10), -5.0), 2.0, "the centre of a hole is 2 m from its wall")
	assert_eq(log.carve(Vector3(10, 0, 11.5), -5.0), 0.5)
	assert_eq(log.carve(Vector3(10, 0, 13), -5.0), -1.0, "near the hole the wall is the closest surface")
	assert_eq(log.carve(Vector3(10, 0, 18), -5.0), -5.0, "further out the ground is untouched")
	assert_eq(log.carve(Vector3(10, 0, 10), 7.0), 7.0, "air stays air")
	assert_eq(log.carve(Vector3(500, 0, 500), -1.0), -1.0)

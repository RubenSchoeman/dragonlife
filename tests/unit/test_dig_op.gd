extends GutTest


func test_pack_round_trip() -> void:
	var op := DigOp.remove_sphere(Vector3(12.345, -6.5, 1000.25), 1.83)
	assert_almost_eq(op.radius, 1.8, 0.0001, "radius is rounded to 0.1 m on creation")
	var bytes := op.pack()
	assert_eq(bytes.size(), DigOp.SIZE)
	var back := DigOp.unpack(bytes)
	assert_eq(back.center, op.center, "the centre survives exactly (f32 both ways)")
	assert_almost_eq(back.radius, op.radius, 0.0001)
	assert_eq(back.kind, DigOp.Kind.REMOVE_SPHERE)


func test_radius_is_clamped() -> void:
	assert_almost_eq(DigOp.remove_sphere(Vector3.ZERO, 100.0).radius, DigOp.MAX_RADIUS, 0.0001)
	assert_almost_eq(DigOp.remove_sphere(Vector3.ZERO, 0.0).radius, DigOp.RADIUS_STEP, 0.0001)


func test_bad_bytes() -> void:
	assert_null(DigOp.unpack(PackedByteArray([1, 2, 3])))
	var bytes := DigOp.remove_sphere(Vector3.ONE, 1.0).pack()
	bytes.encode_u8(12, 99)
	assert_null(DigOp.unpack(bytes), "unknown kind")


func test_bounds_cover_the_sphere() -> void:
	var op := DigOp.remove_sphere(Vector3(10, 0, 0), 2.0)
	assert_true(op.bounds().has_point(Vector3(12, 0, 0)))
	assert_true(op.bounds().has_point(Vector3(10, -2, 0)))

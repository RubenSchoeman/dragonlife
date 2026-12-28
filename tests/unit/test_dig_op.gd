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


func test_level_packs() -> void:
	var op := DigOp.level(Vector3(1.5, 20.25, -3.0), 3.6)
	assert_eq(op.kind, DigOp.Kind.LEVEL)
	var back := DigOp.unpack(op.pack())
	assert_not_null(back)
	assert_eq(back.kind, DigOp.Kind.LEVEL, "the kind survives")
	assert_eq(back.center, op.center)
	assert_almost_eq(back.radius, 3.6, 0.0001)
	assert_eq(op.pack().size(), DigOp.SIZE, "as big as a dig")


func test_level_cuts_and_fills_to_the_floor() -> void:
	var op := DigOp.level(Vector3(0, 10, 0), 3.0)
	# A slope: the ground at 10 + x (sdf = y - ground).
	for x: float in [-1.5, 0.0, 1.5]:
		var ground := 10.0 + x
		for y: float in [9.0, 9.5, 10.5, 12.0]:
			var p := Vector3(x, y, 0.5)
			assert_almost_eq(op.apply_sdf(p, y - ground), y - 10.0, 0.0001, "inside: the floor at 10 (x %.1f, y %.1f)" % [x, y])
	assert_eq(op.apply_sdf(Vector3(0, 14.0, 0), -4.0), -4.0, "rock over the band is left (a shelf)")
	assert_eq(op.apply_sdf(Vector3(0, 8.0, 0), 3.0), 3.0, "air under the band is left")
	assert_eq(op.apply_sdf(Vector3(5, 10.0, 0), -2.0), -2.0, "outside the disc is left")
	var rim := op.apply_sdf(Vector3(2.5, 10.5, 0), -1.5)
	assert_almost_eq(rim, lerpf(-1.5, 0.5, 0.5), 0.0001, "the last metre blends")


func test_level_bounds_and_covers() -> void:
	var op := DigOp.level(Vector3(0, 10, 0), 3.0)
	var box := op.bounds()
	assert_true(box.has_point(Vector3(3.5, 10 + DigOp.LEVEL_UP, 0)), "the cut")
	assert_true(box.has_point(Vector3(-3.5, 10 - DigOp.LEVEL_DOWN, 0)), "the fill")
	assert_true(op.covers(Vector3(1, 10.0, 1)), "something on the floor is cleared")
	assert_true(op.covers(Vector3(1, 9.0, 1)), "something buried by the fill too")
	assert_false(op.covers(Vector3(1, 14.0, 1)), "not over the band")
	assert_false(op.covers(Vector3(4, 10.0, 0)), "nor outside the disc")
	assert_true(op.covers(Vector3(3.5, 10.0, 0), -1.0), "a negative margin grows it")
	assert_false(DigOp.remove_sphere(Vector3.ZERO, 2.0).covers(Vector3(0, 2.5, 0)), "a dig covers its sphere")

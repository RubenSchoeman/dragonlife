extends GutTest
## CaveFinder finds every kind of cave, in air, with room above it.


func test_finds_each_kind_near_the_start() -> void:
	var shape := TerrainShape.new(1)
	for kind: int in CaveFinder.NAMES:
		var p := CaveFinder.find(shape, Vector2.ZERO, kind)
		assert_ne(p, Vector3.INF, "a %s near the start" % CaveFinder.NAMES[kind])
		if p == Vector3.INF:
			continue
		assert_gt(shape.sdf_at(p.x, p.y, p.z), 0.0, "in air")
		assert_lt(shape.sdf_at(p.x, p.y - 1.5, p.z), 0.0, "just above the floor")
		assert_gte(CaveFinder.clear_above(shape, p), CaveFinder.HEADROOM[kind])
		assert_eq(CaveFinder.kind_at(shape, p), kind)


func test_kind_names() -> void:
	assert_eq(CaveFinder.kind_of("cavern"), TerrainShape.CAVERN)
	assert_eq(CaveFinder.kind_of("nope"), -1)
	assert_eq(CaveFinder.kind_at(TerrainShape.new(1), Vector3(0, -500, 0)), -1, "deep rock")

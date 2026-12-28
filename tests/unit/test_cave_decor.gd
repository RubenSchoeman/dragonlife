extends GutTest
## CaveDecor: floors and ceilings found in caves, pieces placed from the seed.

var shape := TerrainShape.new(1)
var defs: Array = []
var cell := Vector2i.ZERO


func before_all() -> void:
	defs = ContentRegistry.all("cave_decor")
	var cavern := CaveFinder.find(shape, Vector2.ZERO, TerrainShape.CAVERN)
	cell = CaveDecor.cell_of(cavern.x, cavern.z)


func test_content() -> void:
	assert_eq(defs.size(), 3)
	for d: CaveDecorDef in defs:
		assert_eq(d.problems().size(), 0, str(d.problems()))


func test_spots_are_cave_floors_and_ceilings() -> void:
	var spots := CaveDecor.spots(shape, 1, cell)
	var floors := 0
	var ceilings := 0
	for s: Array in spots:
		var p: Vector3 = s[0]
		var up := 1.0 if s[1] else -1.0
		assert_gt(shape.sdf_at(p.x, p.y + up * 0.5, p.z), 0.0, "air on the open side")
		assert_lt(shape.sdf_at(p.x, p.y - up * 0.5, p.z), 0.0, "rock on the other side")
		assert_gt(s[2], 0.0, "a clear height")
		if s[1]:
			floors += 1
		else:
			ceilings += 1
	gut.p("%d floors, %d ceilings in cell %s" % [floors, ceilings, cell])
	assert_gt(floors, 5)
	assert_gt(ceilings, 5)


func test_place_is_deterministic_and_points_into_the_air() -> void:
	var a := CaveDecor.place(shape, 1, cell, defs)
	var b := CaveDecor.place(shape, 1, cell, defs)
	var total := 0
	for id: StringName in a:
		assert_eq(a[id].size(), b[id].size())
		var d: CaveDecorDef = ContentRegistry.get_def("cave_decor", id)
		for i in a[id].size():
			var t: Transform3D = a[id][i]
			assert_eq(t, b[id][i])
			var axis := t.basis.y
			assert_true(axis.y < 0.0 if d.place == &"ceiling" else axis.y > 0.0, "%s points away from its rock" % id)
			assert_lte(axis.length(), d.length_max + 0.001)
			var mid := t.origin + axis * 0.5
			assert_gt(shape.sdf_at(mid.x, mid.y, mid.z), 0.0, "%s's middle is in the cave" % id)
		total += a[id].size()
	gut.p("pieces: %s" % str(a.keys().map(func(k: StringName) -> String: return "%s %d" % [k, a[k].size()])))
	assert_gt(total, 3)


func test_none_outside_caves() -> void:
	# Over the sea: no land, no caves.
	var sea := shape.find_water(Vector2.ZERO, 20.0)
	var out := CaveDecor.place(shape, 1, CaveDecor.cell_of(sea.x, sea.y), defs)
	for id: StringName in out:
		assert_eq(out[id].size(), 0)

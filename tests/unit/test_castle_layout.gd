extends GutTest
## CastleDef content and CastleLayout: every style builds a closed ring of
## walls and towers with one open gate, a keep at the back, and open
## courtyard spots. See docs/design/castles.md.

const SEEDS := 24


func _defs() -> Array[CastleDef]:
	var out: Array[CastleDef] = []
	out.assign(ContentRegistry.all("castles"))
	return out


func test_content_has_styles_without_problems() -> void:
	assert_gte(_defs().size(), 2, "at least two castle styles")
	for def in _defs():
		assert_eq(def.problems(), PackedStringArray(), "%s has no problems" % def.id)
		assert_eq(CastleDef.by_id(def.id), def)


func test_problems_catch_bad_numbers() -> void:
	var def := CastleDef.new()
	def.id = &"bad"
	def.biome_weights = {&"plains": 1.0}
	assert_eq(def.problems(), PackedStringArray(), "the defaults are fine")
	def.footprint = CastleSites.FOOTPRINT + 10.0
	assert_eq(def.problems().size(), 1, "too big for the site check")
	def.footprint = 48.0
	def.gate_width = 40.0
	assert_gt(def.problems().size(), 0, "a gate wider than the side")
	def.gate_width = 5.0
	def.keep_size = 40.0
	assert_gt(def.problems().size(), 0, "a keep filling the courtyard")
	def.keep_size = 12.0
	def.biome_weights = {}
	assert_gt(def.problems().size(), 0, "never built")


func test_pick_follows_the_weights() -> void:
	var a := CastleDef.new()
	a.id = &"a"
	a.biome_weights = {&"plains": 1.0, &"forest": 3.0}
	var b := CastleDef.new()
	b.id = &"b"
	b.biome_weights = {&"forest": 1.0}
	var defs := [a, b]
	assert_eq(CastleDef.pick(defs, &"plains", 0.99), a)
	assert_eq(CastleDef.pick(defs, &"forest", 0.5), a)
	assert_eq(CastleDef.pick(defs, &"forest", 0.8), b)
	assert_eq(CastleDef.pick(defs, &"forest", 1.0), b, "a roll of 1 still picks")
	assert_null(CastleDef.pick(defs, &"desert", 0.5))


func test_segments_of_each_kind() -> void:
	for def in _defs():
		var l := CastleLayout.build(def, 1)
		var towers := 4 + 3 * def.side_towers + (2 if def.gate_towers else 0)
		assert_eq(l.of_kind(&"tower").size(), towers, "%s: towers" % def.id)
		assert_eq(l.of_kind(&"gate").size(), 1, "%s: one gate" % def.id)
		assert_eq(l.of_kind(&"keep").size(), 1, "%s: one keep" % def.id)
		assert_gt(l.of_kind(&"wall").size(), 4, "%s: wall pieces" % def.id)
		gut.p("%s: %d segments (%d walls), %d courtyard spots" % [def.id, l.segments.size(), l.of_kind(&"wall").size(), l.spots.size()])
		for i in l.segments.size():
			var s := l.segments[i]
			assert_eq(s.index, i, "indexed in order")
			assert_eq(s.health, def.health_of(s.kind), "%s %s health" % [def.id, s.kind])
			assert_false(s.boxes.is_empty())
			if s.kind == &"wall":
				assert_lte(maxf(s.bounds.size.x, s.bounds.size.z), def.wall_piece + 0.001, "%s: pieces at most wall_piece long" % def.id)
				assert_almost_eq(s.top(), def.wall_height, 0.001)


func test_everything_inside_the_footprint_and_nothing_overlaps() -> void:
	for def in _defs():
		for layout_seed in SEEDS:
			var l := CastleLayout.build(def, layout_seed)
			var half := def.footprint * 0.5 + 0.001
			var boxes := l.all_boxes()
			for b in boxes:
				assert_true(b.position.x >= -half and b.end.x <= half and b.position.z >= -half and b.end.z <= half,
						"%s seed %d: %s inside the footprint" % [def.id, layout_seed, b])
				assert_almost_eq(b.position.y, 0.0 if b.position.y < 0.5 else b.position.y, 0.001)
			for i in boxes.size():
				for j in range(i + 1, boxes.size()):
					assert_false(boxes[i].grow(-0.01).intersects(boxes[j].grow(-0.01)),
							"%s seed %d: boxes %s and %s overlap" % [def.id, layout_seed, boxes[i], boxes[j]])


func test_ring_is_closed_but_for_the_gate() -> void:
	for def in _defs():
		for layout_seed in SEEDS:
			var l := CastleLayout.build(def, layout_seed)
			var r := def.footprint * 0.5 - def.tower_size * 0.5
			var gaps := 0
			for side in 4:
				var u := -r
				while u <= r:
					var p := CastleLayout._side_point(side, u, r)
					var in_gate := side == l.gate_side and absf(u) < def.gate_width * 0.5 - 0.05
					var low := l.is_solid(p + Vector3.UP * 1.0)
					var high := l.is_solid(p + Vector3.UP * (def.gate_height + 0.5))
					if in_gate:
						assert_false(low, "%s seed %d: the gate is open at u %.1f" % [def.id, layout_seed, u])
						assert_true(high, "%s seed %d: a lintel over the gate" % [def.id, layout_seed])
					elif not low:
						gaps += 1
					u += 0.5
			assert_eq(gaps, 0, "%s seed %d: no gaps in the walls" % [def.id, layout_seed])


func test_gate_leads_into_the_courtyard() -> void:
	for def in _defs():
		var sides := {}
		for layout_seed in SEEDS:
			var l := CastleLayout.build(def, layout_seed)
			sides[l.gate_side] = true
			assert_almost_eq(l.gate_out.length(), 1.0, 0.001)
			# Walk from 4 m outside to 8 m inside, through the opening.
			for step in 25:
				var p := l.gate + l.gate_out * (4.0 - step * 0.5) + Vector3.UP
				assert_false(l.is_solid(p), "%s seed %d: the way through the gate is open at %s" % [def.id, layout_seed, p])
			var inside := l.gate - l.gate_out * 8.0
			var near_gate := false
			for s in l.spots:
				if s.distance_to(Vector3(inside.x, 0.0, inside.z)) < CastleLayout.SPOT_STEP * 1.5:
					near_gate = true
			assert_true(near_gate, "%s seed %d: open ground inside the gate" % [def.id, layout_seed])
		assert_eq(sides.size(), 4, "%s: the gate is on every side for some seed" % def.id)


func test_keep_at_the_back_with_a_courtyard() -> void:
	for def in _defs():
		for layout_seed in SEEDS:
			var l := CastleLayout.build(def, layout_seed)
			var keep := l.of_kind(&"keep")[0]
			var c := keep.bounds.get_center()
			assert_lt(Vector3(c.x, 0.0, c.z).dot(l.gate_out), 0.0, "%s seed %d: the keep is at the back" % [def.id, layout_seed])
			assert_true(l.courtyard.grow(0.001).encloses(AABB(Vector3(keep.bounds.position.x, 0.0, keep.bounds.position.z),
					Vector3(keep.bounds.size.x, 0.0, keep.bounds.size.z))), "%s seed %d: the keep is inside the walls" % [def.id, layout_seed])
			assert_almost_eq(keep.top(), def.keep_height, 0.001)
			assert_gt(l.spots.size(), 20, "%s seed %d: courtyard room" % [def.id, layout_seed])
			for s in l.spots:
				assert_false(l.is_solid(s + Vector3.UP * 0.5, CastleLayout.SPOT_CLEARANCE - 0.01), "%s: spot %s is open" % [def.id, s])


func test_catapult_spots_and_wall_walk() -> void:
	for def in _defs():
		for layout_seed in SEEDS:
			var l := CastleLayout.build(def, layout_seed)
			assert_eq(l.catapult_spots.size(), def.catapults, "%s seed %d: a spot per catapult" % [def.id, layout_seed])
			for i in l.catapult_spots.size():
				assert_true(l.spots.has(l.catapult_spots[i]), "on an open spot")
				for j in range(i + 1, l.catapult_spots.size()):
					assert_gte(l.catapult_spots[i].distance_to(l.catapult_spots[j]), 6.0, "catapults apart")
			assert_eq(l.wall_walk.size(), l.of_kind(&"wall").size(), "a wall-walk spot per piece")
			for p in l.wall_walk:
				assert_almost_eq(p.y, def.wall_height, 0.001)


func test_same_seed_same_layout() -> void:
	for def in _defs():
		var a := CastleLayout.build(def, 77)
		var b := CastleLayout.build(def, 77)
		assert_eq(a.segments.size(), b.segments.size())
		for i in a.segments.size():
			assert_eq(a.segments[i].bounds, b.segments[i].bounds)
		assert_eq(a.gate_side, b.gate_side)
		assert_eq(a.catapult_spots, b.catapult_spots)


func test_site_builds_its_layout() -> void:
	var site := CastleSite.new()
	site.def = _defs()[0]
	site.layout_seed = 5
	assert_not_null(site.layout())
	assert_eq(site.layout(), site.layout(), "built once")
	assert_eq(site.layout().gate_side, CastleLayout.build(site.def, 5).gate_side)

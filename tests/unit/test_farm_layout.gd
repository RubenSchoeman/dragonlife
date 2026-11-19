extends GutTest
## FarmDef and FarmLayout: every style packs its barn, house, pens and well
## into its yard for any seed, clear of each other and of the lane from the
## gate; fences close the yard but for the gate and each pen but for its
## gate. See docs/design/farms.md.

const SEEDS := 24


func _styles() -> Array[FarmDef]:
	var out: Array[FarmDef] = []
	out.assign(ContentRegistry.all("farms"))
	return out


func test_styles_in_content_are_sound() -> void:
	var styles := _styles()
	assert_gte(styles.size(), 3, "farm, dairy and grain")
	for def in styles:
		assert_eq(def.problems().size(), 0, "%s: %s" % [def.id, def.problems()])
		assert_eq(FarmDef.by_id(def.id), def)


func test_problems_catch_bad_numbers() -> void:
	var bad := FarmDef.new()
	bad.yard = FarmSites.YARD + 4.0
	bad.plots = 4
	bad.pens = {&"cow": 0}
	bad.plot_size = 2.0
	var text := " ".join(bad.problems())
	for word: String in ["yard", "crop weights", "pen 'cow'", "plot_size", "biome weights"]:
		assert_true(text.contains(word), "reports %s: %s" % [word, text])


func test_pick_by_biome_weights() -> void:
	var a := FarmDef.new()
	a.id = &"a"
	a.biome_weights = {&"plains": 1.0}
	var b := FarmDef.new()
	b.id = &"b"
	b.biome_weights = {&"plains": 3.0, &"forest": 1.0}
	assert_eq(FarmDef.pick([a, b], &"plains", 0.1), a)
	assert_eq(FarmDef.pick([a, b], &"plains", 0.5), b)
	assert_eq(FarmDef.pick([a, b], &"forest", 0.0), b)
	assert_null(FarmDef.pick([a, b], &"desert", 0.5))


func test_every_style_packs_its_yard() -> void:
	for def in _styles():
		for s in SEEDS:
			_check_layout(FarmLayout.build(def, s * 7919 + 13), "%s seed %d" % [def.id, s])


func _check_layout(l: FarmLayout, label: String) -> void:
	var half := l.def.yard * 0.5
	assert_eq(l.unplaced.size(), 0, "%s: all fits (%s)" % [label, l.unplaced])
	assert_not_null(l.house, "%s: house" % label)
	assert_not_null(l.barn, "%s: barn" % label)
	assert_not_null(l.well, "%s: well" % label)
	assert_eq(l.pens.size(), l.def.pens.size(), "%s: a pen per kind" % label)
	var yard := AABB(Vector3(-half, -0.01, -half), Vector3(half * 2.0, 50.0, half * 2.0)).grow(0.001)
	for seg in l.segments:
		assert_eq(seg.index, l.segments.find(seg))
		assert_gt(seg.health, 0.0, "%s: %s has health" % [label, seg.kind])
		for b in seg.boxes:
			assert_true(yard.encloses(b), "%s: %s inside the yard" % [label, seg.kind])
	# Buildings, well and pens keep GAP apart and off the lane.
	var pieces: Array[Rect2] = []
	for seg: CastleSegment in [l.house, l.barn, l.well]:
		pieces.append(Rect2(seg.bounds.position.x, seg.bounds.position.z, seg.bounds.size.x, seg.bounds.size.z))
	for pen in l.pens:
		pieces.append(pen.rect)
	for i in pieces.size():
		assert_false(pieces[i].intersects(l.lane), "%s: piece %d off the lane" % [label, i])
		for j in range(i + 1, pieces.size()):
			assert_false(pieces[i].grow(FarmLayout.GAP - 0.01).intersects(pieces[j]), "%s: pieces %d and %d apart" % [label, i, j])
	# The lane and the gate are open from the gate to the middle.
	var z := -half + 0.2
	while z < 0.0:
		assert_false(l.is_solid(Vector3(0.0, 0.5, z)), "%s: lane open at z %.1f" % [label, z])
		z += 1.0
	assert_almost_eq(l.gate.z, -half, 0.001)
	# The yard fence is closed elsewhere: points just inside each side, off
	# the gate, are fenced.
	for t in [-0.8, -0.4, 0.4, 0.8]:
		var e := half - FarmLayout.FENCE_THICK * 0.5
		for p: Vector3 in [Vector3(t * half, 0.5, e), Vector3(e, 0.5, t * half), Vector3(-e, 0.5, t * half)]:
			assert_true(l.is_solid(p), "%s: fence at %s" % [label, p])
		if absf(t * half) > l.def.gate_width * 0.5 + 0.5:
			assert_true(l.is_solid(Vector3(t * half, 0.5, -e)), "%s: front fence at %.1f" % [label, t])
	# Doors open onto the yard.
	for door: Vector3 in [l.house_door, l.barn_door]:
		assert_false(l.is_solid(door + Vector3(0.0, 0.5, 0.0)), "%s: door clear" % label)
		assert_true(absf(door.x) < half and absf(door.z) < half, "%s: door inside" % label)
	for pen in l.pens:
		_check_pen(l, pen, label)
	assert_gt(l.spots.size(), 10, "%s: open spots for people" % label)
	for sp in l.spots:
		assert_false(l.is_solid(sp + Vector3(0.0, 0.5, 0.0), FarmLayout.SPOT_CLEARANCE - 0.01), "%s: spot clear" % label)


func _check_pen(l: FarmLayout, pen: FarmPen, label: String) -> void:
	var what := "%s pen %s" % [label, pen.kind]
	assert_eq(pen.heads, int(l.def.pens[pen.kind]))
	assert_eq(l.pen_of(pen.kind), pen)
	assert_gte(pen.rect.size.x * pen.rect.size.y, pen.heads * l.def.area_per_head(pen.kind) - 0.01, "%s: room for its heads" % what)
	var gates := 0
	for i in pen.segments:
		var seg := l.segments[i]
		if seg.kind == &"pen_gate":
			gates += 1
			assert_true(seg.bounds.grow(0.01).has_point(pen.gate + Vector3(0.0, 0.5, 0.0)), "%s: gate where it says" % what)
		else:
			assert_eq(seg.kind, &"pen_fence")
	assert_eq(gates, 1, "%s: one gate" % what)
	# The gate faces the yard's middle: it is on the side nearest it.
	var c := pen.rect.get_center()
	assert_lt(Vector2(pen.gate.x, pen.gate.z).length(), c.length() + 0.01, "%s: gate on the inner side" % what)
	# Closed: every side's middle (but the gate's) and corners are fenced.
	var r := pen.rect
	for p: Vector2 in [Vector2(r.position.x, c.y), Vector2(r.end.x, c.y), Vector2(c.x, r.position.y), Vector2(c.x, r.end.y)]:
		var at := Vector3(p.x, 0.5, p.y)
		assert_true(l.is_solid(at, 0.05), "%s: fenced at %s" % [what, at])
	assert_gte(pen.spots.size(), mini(pen.heads, 4), "%s: spots" % what)
	for sp in pen.spots:
		assert_true(pen.has(sp, 0.5), "%s: spot inside" % what)
		assert_false(l.is_solid(sp + Vector3(0.0, 0.5, 0.0)), "%s: spot open" % what)


func test_same_seed_same_layout_mirror_varies() -> void:
	var def := _styles()[0]
	var a := FarmLayout.build(def, 42)
	var b := FarmLayout.build(def, 42)
	assert_eq(a.segments.size(), b.segments.size())
	for i in a.segments.size():
		assert_eq(a.segments[i].bounds, b.segments[i].bounds)
	var sides := {}
	for s in SEEDS:
		sides[signf(FarmLayout.build(def, s * 7919 + 13).barn.bounds.get_center().x)] = true
	assert_eq(sides.size(), 2, "the barn stands left on some farms, right on others")

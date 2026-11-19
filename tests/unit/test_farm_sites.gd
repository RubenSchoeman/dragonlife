extends GutTest
## FarmSites: a castle's farms, from the seed and the castle alone: NEAR..FAR
## m out, dry and flat enough, spaced, nearer their own castle than any other,
## clear of nests and lairs, with no deep water on the way.
## See docs/design/farms.md.

## Cells looked at: 7 x 7 round the world's middle.
const SPAN := 3

var _shape: TerrainShape
var _biomes: BiomeSet
var _nests: Array[Vector2] = []
var _territories: Territories
var _castles: CastleSites
var _sites: FarmSites
var _castle_list: Array[CastleSite] = []
var _all: Array[FarmSite] = []


func before_all() -> void:
	_shape = TerrainShape.new(1)
	_biomes = BiomeSet.load_content()
	var species: Array[DragonDef] = []
	var nest_sites := NestSites.new(_shape, _biomes)
	for id in ContentRegistry.ids(&"dragons"):
		var def := DragonDef.load_by_id(id)
		species.append(def)
		if nest_sites.site_of(def) != Vector2.INF:
			_nests.append(nest_sites.site_of(def))
	_territories = Territories.new(_shape, _biomes, species, _nests, GrowthRules.stages())
	_castles = CastleSites.new(_shape, _biomes, _nests, _territories)
	_sites = FarmSites.new(_castles)
	for x in range(-SPAN, SPAN + 1):
		for z in range(-SPAN, SPAN + 1):
			var c := _castles.site_of(Vector2i(x, z))
			if c != null:
				_castle_list.append(c)
	var started := Time.get_ticks_usec()
	for c in _castle_list:
		_all.append_array(_sites.farms_of(c))
	gut.p("%d farms round %d castles, %.2f ms a castle" % [_all.size(), _castle_list.size(),
			(Time.get_ticks_usec() - started) / 1000.0 / maxf(_castle_list.size(), 1.0)])
	gut.p("spots failed: %s" % _sites.rejected)


func test_enough_farms_within_the_styles_counts() -> void:
	var none := 0
	for c in _castle_list:
		var farms := _sites.farms_of(c)
		var line := "%s %s: %d farms" % [c.def.id, c.id, farms.size()]
		for f in farms:
			line += "\n    " + f.describe()
		gut.p(line)
		assert_lte(farms.size(), c.def.farms_max, "%s: no more than its style's" % c.id)
		if farms.is_empty():
			none += 1
	assert_gt(_all.size(), _castle_list.size(), "most castles have farms (more farms than castles)")
	assert_lt(none, _castle_list.size() / 3, "few castles have no farm at all")


func test_ids_and_lookups() -> void:
	for f in _all:
		assert_eq(String(f.id), "%s/%d" % [f.castle_id, f.index])
		assert_eq(_sites.by_id(f.id), f, "found again by id %s" % f.id)
		assert_eq(_sites.covering(f.centre.x, f.centre.z), f)
		assert_true(_sites.near(f.centre + Vector3(20.0, 0.0, 0.0), 50.0).has(f))
		var rect := Rect2(f.centre.x - 5.0, f.centre.z - 5.0, 10.0, 10.0)
		assert_true(_sites.touching(rect).has(f), "touching finds %s" % f.id)
	for bad: StringName in [&"nonsense", &"0_0", &"0_0/x", &"0_0/9", &"0_0/-1"]:
		assert_null(_sites.by_id(bad), "no farm %s" % bad)
	for c in _castle_list:
		var farms := _sites.farms_of(c)
		for i in farms.size():
			assert_eq(farms[i].index, i, "indexes count up from 0")


func test_farms_are_dry_flat_and_in_a_human_biome() -> void:
	var half := FarmSites.YARD * 0.5
	for f in _all:
		var label := f.describe()
		assert_true(_sites.build_biomes.has(_biomes.biome_at(_shape, f.centre.x, f.centre.z).id), "%s: biome" % label)
		assert_lte(f.ground_high - f.ground_low, FarmSites.MAX_BUMP, "%s: flat enough" % label)
		assert_almost_eq(f.base, f.ground_high + FarmSites.PLINTH_LIFT, 0.001)
		assert_almost_eq(f.centre.y, f.base, 0.001)
		for corner: Vector2 in [Vector2.ZERO, Vector2(-half, -half), Vector2(half, -half), Vector2(-half, half), Vector2(half, half)]:
			var p := Vector2(f.centre.x, f.centre.z) + corner.rotated(f.yaw)
			var h := _shape.height_at(p.x, p.y)
			assert_gte(h, FarmSites.MIN_HEIGHT, "%s: dry at %s" % [label, corner])
			assert_between(h, f.ground_low - 0.001, f.ground_high + 0.001, "%s: ground at %s" % [label, corner])


func test_farms_lie_round_their_castle_and_face_it() -> void:
	for f in _all:
		var c := _castles.by_id(f.castle_id)
		var d := CastleSites.flat(f.centre, c.centre)
		assert_between(d, FarmSites.NEAR - 0.01, FarmSites.FAR + 0.01, "%s: distance" % f.id)
		assert_almost_eq(f.distance, d, 0.01)
		assert_false(c.covers(f.centre.x, f.centre.z, FarmSites.YARD), "%s: clear of the castle" % f.id)
		# The yard's front (local -z) points at the castle.
		var front := f.transform().basis * Vector3(0.0, 0.0, -1.0)
		var to_castle := Vector3(c.centre.x - f.centre.x, 0.0, c.centre.z - f.centre.z).normalized()
		assert_gt(front.dot(to_castle), 0.999, "%s: faces its castle" % f.id)
		assert_true(_sites.dry_way(Vector2(f.centre.x, f.centre.z), Vector2(c.centre.x, c.centre.z)), "%s: dry way" % f.id)
		for other in _castles.near(f.centre, FarmSites.FAR * 3.0):
			if other != c:
				assert_gte(CastleSites.flat(f.centre, other.centre), d + FarmSites.MARGIN, "%s: nearer its own castle than %s" % [f.id, other.id])


func test_farms_are_spaced_and_clear_of_nests_and_lairs() -> void:
	for i in _all.size():
		var f := _all[i]
		for j in range(i + 1, _all.size()):
			assert_gte(CastleSites.flat(f.centre, _all[j].centre), FarmSites.APART, "%s and %s apart" % [f.id, _all[j].id])
		var at := Vector2(f.centre.x, f.centre.z)
		for nest in _nests:
			assert_gte(nest.distance_to(at), FarmSites.CLEARANCE, "%s: clear of nest" % f.id)
		var t := _territories.nearest(f.centre, FarmSites.CLEARANCE + 1000.0)
		if t != null:
			assert_gte(Territories.flat(t.lair, f.centre), FarmSites.CLEARANCE, "%s: clear of lair" % f.id)


func test_every_farm_has_a_style_by_its_biome() -> void:
	var styles := {}
	for f in _all:
		assert_not_null(f.def, "%s: style" % f.id)
		if f.def != null:
			assert_gt(float(f.def.biome_weights.get(f.biome, 0.0)), 0.0, "%s: its style is built in %s" % [f.id, f.biome])
			styles[f.def.id] = int(styles.get(f.def.id, 0)) + 1
			assert_not_null(f.layout(), "%s: layout" % f.id)
			assert_eq(f.layout(), f.layout(), "cached")
	gut.p("styles: %s" % styles)
	assert_eq(styles.size(), _sites.defs.size(), "every style is built somewhere")


func test_plots_lie_round_the_yard_on_gentle_dry_ground() -> void:
	var started := Time.get_ticks_usec()
	var total := 0
	var wanted := 0
	var short := 0
	for f in _all:
		var plots := _sites.plots_of(f)
		assert_eq(_sites.plots_of(f), plots, "kept")
		total += plots.size()
		wanted += f.def.plots
		if plots.size() < f.def.plots:
			short += 1
		var castle := _castles.by_id(f.castle_id)
		var max_rise := f.def.plot_size * tan(deg_to_rad(f.def.max_field_slope))
		for i in plots.size():
			var p := plots[i]
			var what := "%s plot %d" % [f.id, i]
			assert_eq(p.index, i)
			assert_eq(p.size, f.def.plot_size)
			assert_lte(p.rise, max_rise + 0.001, "%s: gentle" % what)
			assert_gte(p.centre.y, TerrainShape.SEA_LEVEL + FarmSites.WADE, "%s: dry" % what)
			# Off the terrace by PLOT_GAP, and not in front of the gate.
			assert_gte(maxf(absf(p.local.x), absf(p.local.z)) - p.size * 0.5, f.footprint * 0.5 + FarmSites.PLOT_GAP - 0.001, "%s: off the yard" % what)
			assert_false(absf(p.local.x) < 0.01 and p.local.z < 0.0, "%s: off the lane to the castle" % what)
			var world := f.transform() * p.local
			assert_almost_eq(world.x, p.centre.x, 0.01)
			assert_almost_eq(world.z, p.centre.z, 0.01)
			assert_false(castle.covers(p.centre.x, p.centre.z, FarmSites.PLOT_CASTLE), "%s: off the castle" % what)
			assert_false(f.covers(p.centre.x, p.centre.z, p.size * 0.5 - 0.01), "%s: off its yard" % what)
			for other in _all:
				if other != f:
					assert_lt(CastleSites.flat(p.centre, f.centre), CastleSites.flat(p.centre, other.centre), "%s: nearer its own farm" % what)
			for j in range(i + 1, plots.size()):
				assert_ne(p.local, plots[j].local, "%s: one plot a cell" % what)
	gut.p("%d of %d plots wanted; %d farms short; %.2f ms a farm" % [total, wanted, short,
			(Time.get_ticks_usec() - started) / 1000.0 / maxf(_all.size(), 1.0)])
	assert_gt(total, wanted / 2, "most plots wanted are found")


func test_yaw_facing_and_covers() -> void:
	for dir: Vector2 in [Vector2(1, 0), Vector2(0, 1), Vector2(-1, -1).normalized(), Vector2(0.3, -0.9).normalized()]:
		var f := FarmSite.new()
		f.yaw = FarmSite.yaw_facing(dir)
		var front := f.transform().basis * Vector3(0.0, 0.0, -1.0)
		assert_almost_eq(Vector2(front.x, front.z).dot(dir), 1.0, 0.0001, "faces %s" % dir)
	var s := FarmSite.new()
	s.centre = Vector3(10.0, 0.0, 20.0)
	s.footprint = 30.0
	s.yaw = 0.3
	var corner := s.transform() * Vector3(14.5, 0.0, 14.5)
	assert_true(s.covers(corner.x, corner.z))
	var past := s.transform() * Vector3(15.5, 0.0, 0.0)
	assert_false(s.covers(past.x, past.z))
	assert_true(s.covers(past.x, past.z, 1.0))


func test_same_seed_same_farms() -> void:
	var castles := CastleSites.new(TerrainShape.new(1), _biomes, _nests, _territories)
	var again := FarmSites.new(castles)
	for c in _castle_list.slice(0, 6):
		var a := _sites.farms_of(c)
		var b := again.farms_of(castles.by_id(c.id))
		assert_eq(a.size(), b.size(), "castle %s" % c.id)
		for i in mini(a.size(), b.size()):
			assert_eq(a[i].centre, b[i].centre)
			assert_eq(a[i].yaw, b[i].yaw)
			assert_eq(a[i].layout_seed, b[i].layout_seed)


func test_a_style_without_farms_has_none() -> void:
	var c := CastleSite.new()
	c.id = &"test"
	c.def = CastleDef.new()
	c.def.farms_min = 0
	c.def.farms_max = 0
	assert_eq(_sites.farms_of(c).size(), 0)
	assert_eq(_sites.farms_of(null).size(), 0)


func test_castle_styles_ask_for_farms() -> void:
	for def: CastleDef in ContentRegistry.all("castles"):
		assert_eq(def.problems().size(), 0, "%s: %s" % [def.id, def.problems()])
		assert_gt(def.farms_max, 0, "%s has farms" % def.id)
	var bad := CastleDef.new()
	bad.biome_weights = {&"plains": 1.0}
	bad.farms_min = 3
	bad.farms_max = 2
	assert_true(" ".join(bad.problems()).contains("farms"), "min over max is a problem")

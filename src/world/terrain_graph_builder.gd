class_name TerrainGraphBuilder
extends RefCounted
## Builds the voxel generator graph for a `TerrainShape`. The graph must compute
## exactly what `TerrainShape.sdf_at` computes — change both together.
##
## Helper convention: an input given as `int` is a node id (its first output);
## an input given as `float` is a constant.


var _g: VoxelGraphFunction


## Returns a compiled generator, or null if the graph failed to compile.
static func build(shape: TerrainShape) -> VoxelGeneratorGraph:
	var generator := VoxelGeneratorGraph.new()
	var builder := TerrainGraphBuilder.new()
	builder._g = generator.get_main_function()
	builder._build(shape)
	var result: Dictionary = generator.compile()
	if not result.get("success", false):
		push_error("Terrain graph failed to compile: %s" % result)
		return null
	return generator


func _build(s: TerrainShape) -> void:
	var x := _n(VoxelGraphFunction.NODE_INPUT_X)
	var y := _n(VoxelGraphFunction.NODE_INPUT_Y)
	var z := _n(VoxelGraphFunction.NODE_INPUT_Z)
	if s is TestLevelShape:
		_build_test_level(x, y, z)
		return
	if s is CaveLevelShape:
		_build_cave_level(s as CaveLevelShape, x, y, z)
		return

	# --- 2D part: ground height (mirrors TerrainShape.sample) ----------------
	var c := _noise2(s.continent, x, z)
	var m := _noise2(s.mountain, x, z)
	var t := _noise2(s.temperature, x, z)
	var w := _noise2(s.moisture, x, z)

	var land := _ss(c, -0.4, 0.05)
	var inland := _ss(c, 0.05, 0.45)
	var dry := _mul(_ss(t, 0.1, 0.4), _sub(1.0, _ss(w, -0.35, -0.05)))
	var wetlow := _mul(_ss(w, 0.15, 0.4), _sub(1.0, _ss(m, 0.0, 0.3)))
	var volc := _mul(_ss(_noise2(s.volcanic, x, z), 0.2, 0.55), inland)
	var mount := _mul(_ss(m, -0.05, 0.45), inland)
	var rough := _max(_sub(_sub(1.0, _mul(dry, 0.6)), _mul(wetlow, 0.8)), 0.15)

	var base := _add(_mix(TerrainShape.SEA_FLOOR, TerrainShape.LAND_BASE, land), _mul(inland, TerrainShape.INLAND_LIFT))
	base = _mix(base, TerrainShape.SWAMP_LEVEL, _mul(wetlow, inland))
	var r01 := _add(_mul(_noise2(s.ridge, x, z), 0.5), 0.5)
	var h := base
	var hill := _noise2(s.hills, x, z)
	h = _add(h, _mul(_mul(hill, _add(5.0, _mul(land, 20.0))), rough))
	h = _add(h, _mul(_mul(mount, _mul(r01, r01)), _mul(_sub(1.0, _mul(wetlow, 0.6)), TerrainShape.MOUNTAIN_HEIGHT)))
	h = _add(h, _mul(volc, _add(TerrainShape.VOLCANO_BASE, _mul(r01, TerrainShape.VOLCANO_RIDGE))))
	var basin := _mul(_mul(_ss(_noise2(s.lake, x, z), 0.35, 0.55), inland), _sub(1.0, _ss(h, 30.0, 70.0)))
	h = _mix(h, TerrainShape.LAKE_BED, basin)

	# --- 3D part: caves (mirrors TerrainShape.cave_value) --------------------
	var depth := _sub(h, y)
	var mask := _mul(_ss(h, TerrainShape.CAVE_LAND_FROM, TerrainShape.CAVE_LAND_TO),
			_sub(1.0, _ss(depth, TerrainShape.CAVE_DEEP_FROM, TerrainShape.CAVE_DEEP_TO)))
	var mouth := _ss(hill, 0.25, 0.45)
	var yq := _mul(y, TerrainShape.CAVE_Y_SQUASH)
	# Spaghetti tunnels.
	var open := _mix(_ss(depth, 3.0, 12.0), 1.0, mouth)
	var a := _noise3(s.cave_a, x, yq, z)
	var b := _noise3(s.cave_b, x, yq, z)
	var dist := _n(VoxelGraphFunction.NODE_SQRT, [_add(_mul(a, a), _mul(b, b))])
	var radius := _mix(TerrainShape.TUNNEL_RADIUS_MIN, TerrainShape.TUNNEL_RADIUS_MAX,
			_add(_mul(_noise2(s.cave_width, x, z), 0.5), 0.5))
	var tunnel := _mul(_sub(_mul(_mul(mask, open), radius), dist), TerrainShape.TUNNEL_SCALE)
	# Noodle passages.
	var nopen := _mix(_ss(depth, TerrainShape.NOODLE_FROM, TerrainShape.NOODLE_TO), 1.0, mouth)
	var na := _noise3(s.noodle_a, x, yq, z)
	var nb := _noise3(s.noodle_b, x, yq, z)
	var ndist := _n(VoxelGraphFunction.NODE_SQRT, [_add(_mul(na, na), _mul(nb, nb))])
	var noodle := _mul(_sub(_mul(_mul(mask, nopen), TerrainShape.NOODLE_RADIUS), ndist), TerrainShape.NOODLE_SCALE)
	# Cheese caverns with pillars, kept off the surface.
	var room := _sub(
			_mul(_sub(_noise3(s.cheese, x, _mul(y, TerrainShape.CHEESE_Y_SQUASH), z), TerrainShape.CHEESE_THRESHOLD), TerrainShape.CHEESE_SCALE),
			_mul(_sub(1.0, _ss(depth, TerrainShape.CHEESE_GUARD_FROM, TerrainShape.CHEESE_GUARD_TO)), TerrainShape.CHEESE_GUARD))
	room = _min(room, _mul(_sub(TerrainShape.PILLAR_THRESHOLD, _noise2(s.pillar, x, z)), TerrainShape.PILLAR_SCALE))
	var cave := _sub(_max(_max(tunnel, noodle), room), _mul(_sub(1.0, mask), TerrainShape.CAVE_OFF))
	_n(VoxelGraphFunction.NODE_OUTPUT_SDF, [_max(_sub(y, h), cave)])


## The test level (mirrors TestLevelShape.sdf_with_height): flat ground
## with the pools (TestLevelShape.ground_at), and its blocks and ramps.
func _build_test_level(x: int, y: int, z: int) -> void:
	var g := TestLevelShape.GROUND
	var profile := TestLevelShape.POOL_PROFILE
	var h: Variant = null
	for pc in TestLevelShape.POOL_CENTRES:
		var px := _sub(x, pc.x)
		var pz := _sub(z, pc.y)
		var d := _n(VoxelGraphFunction.NODE_SQRT, [_add(_mul(px, px), _mul(pz, pz))])
		var ph: Variant = profile[0].y
		for i in profile.size() - 1:
			var a := profile[i]
			var b := profile[i + 1]
			# clamp((d - a.x) / (b.x - a.x), 0, 1) * (b.y - a.y)
			var t := _min(_max(_mul(_sub(d, a.x), 1.0 / (b.x - a.x)), 0.0), 1.0)
			ph = _add(ph, _mul(t, b.y - a.y))
		h = ph if h == null else _min(h, ph)
	var sdf := _sub(y, h)
	for b: Dictionary in TestLevelShape.BLOCKS:
		var bottom := g + float(b["from"])
		var low := minf(bottom, g - TestLevelShape.SINK) if bottom <= g else bottom
		sdf = _min(sdf, _box(x, y, z, b["centre"], b["half"], low, g + float(b["to"])))
	for r: Dictionary in TestLevelShape.RAMPS:
		var c: Vector2 = r["centre"]
		var half: Vector2 = r["half"]
		var slope := float(r["slope"])
		var box := _box(x, y, z, c, half, g - TestLevelShape.SINK, g + float(r["to"]))
		# (y - g - (x - west) * tan) * cos
		var rise := _mul(_sub(x, c.x - half.x), tan(slope))
		var top := _mul(_sub(_sub(y, g), rise), cos(slope))
		sdf = _min(sdf, _max(box, top))
	_n(VoxelGraphFunction.NODE_OUTPUT_SDF, [sdf])


## A cave test level (mirrors CaveLevelShape.sdf_with_height without its
## FAR clamp): the flat surface over rock, less every room and tunnel.
func _build_cave_level(s: CaveLevelShape, x: int, y: int, z: int) -> void:
	var w := CaveLevelLayout.WOBBLE
	var n := _noise3(s.wobble, x, y, z)
	var caves: Variant = null
	for r: Dictionary in s.layout.rooms:
		var c: Vector3 = r["centre"]
		var radii: Vector3 = r["radii"]
		var qx := _mul(_sub(x, c.x), 1.0 / radii.x)
		var qy := _mul(_sub(y, c.y), 1.0 / radii.y)
		var qz := _mul(_sub(z, c.z), 1.0 / radii.z)
		var length := _n(VoxelGraphFunction.NODE_SQRT, [_add(_add(_mul(qx, qx), _mul(qy, qy)), _mul(qz, qz))])
		var shell := _mul(_sub(_sub(length, 1.0), _mul(n, w)), minf(minf(radii.x, radii.y), radii.z))
		var room := _max(shell, _sub(float(r["floor"]), y))
		caves = room if caves == null else _min(caves, room)
	for t: Dictionary in s.layout.tunnels:
		var a: Vector3 = t["a"]
		var ab: Vector3 = (t["b"] as Vector3) - a
		var px := _sub(x, a.x)
		var py := _sub(y, a.y)
		var pz := _sub(z, a.z)
		var along := _mul(_add(_add(_mul(px, ab.x), _mul(py, ab.y)), _mul(pz, ab.z)), 1.0 / ab.length_squared())
		along = _max(_min(along, 1.0), 0.0)
		# p - q, q = a + ab * along
		var dx := _sub(px, _mul(along, ab.x))
		var dy := _sub(py, _mul(along, ab.y))
		var dz := _sub(pz, _mul(along, ab.z))
		var dist := _n(VoxelGraphFunction.NODE_SQRT, [_add(_add(_mul(dx, dx), _mul(dy, dy)), _mul(dz, dz))])
		var radius := float(t["radius"])
		var tube := _sub(_sub(dist, radius), _mul(n, radius * w))
		if t["flat"]:
			# floor = q.y - radius * cut, so floor - y = -dy - radius * cut
			tube = _max(tube, _sub(_mul(dy, -1.0), radius * CaveLevelLayout.FLOOR_CUT))
		caves = _min(caves, tube)
	_n(VoxelGraphFunction.NODE_OUTPUT_SDF, [_max(_sub(y, CaveLevelShape.SURFACE), _mul(caves, -1.0))])


## A box's distance-like value (as TestLevelShape._box, `bottom` already
## sunk).
func _box(x: int, y: int, z: int, c: Vector2, half: Vector2, bottom: float, top: float) -> int:
	var dx := _max(_sub(x, c.x + half.x), _sub(c.x - half.x, x))
	var dz := _max(_sub(z, c.y + half.y), _sub(c.y - half.y, z))
	var dy := _max(_sub(y, top), _sub(bottom, y))
	return _max(_max(dx, dz), dy)


func _n(type: int, inputs: Array = [], params: Dictionary = {}) -> int:
	var id := _g.create_node(type, Vector2.ZERO)
	for i in inputs.size():
		var input: Variant = inputs[i]
		if typeof(input) == TYPE_INT:
			_g.add_connection(input, 0, id, i)
		else:
			_g.set_node_default_input(id, i, float(input))
	for key: String in params:
		_g.set_node_param_by_name(id, key, params[key])
	return id


func _add(a: Variant, b: Variant) -> int:
	return _n(VoxelGraphFunction.NODE_ADD, [a, b])


func _sub(a: Variant, b: Variant) -> int:
	return _n(VoxelGraphFunction.NODE_SUBTRACT, [a, b])


func _mul(a: Variant, b: Variant) -> int:
	return _n(VoxelGraphFunction.NODE_MULTIPLY, [a, b])


func _max(a: Variant, b: Variant) -> int:
	return _n(VoxelGraphFunction.NODE_MAX, [a, b])


func _min(a: Variant, b: Variant) -> int:
	return _n(VoxelGraphFunction.NODE_MIN, [a, b])


func _mix(a: Variant, b: Variant, ratio: Variant) -> int:
	return _n(VoxelGraphFunction.NODE_MIX, [a, b, ratio])


## smoothstep(edge0, edge1, x)
func _ss(x: int, edge0: float, edge1: float) -> int:
	return _n(VoxelGraphFunction.NODE_SMOOTHSTEP, [x], {"edge0": edge0, "edge1": edge1})


func _noise2(noise: ZN_FastNoiseLite, x: int, z: int) -> int:
	return _n(VoxelGraphFunction.NODE_FAST_NOISE_2D, [x, z], {"noise": noise})


func _noise3(noise: ZN_FastNoiseLite, x: int, y: int, z: int) -> int:
	return _n(VoxelGraphFunction.NODE_FAST_NOISE_3D, [x, y, z], {"noise": noise})

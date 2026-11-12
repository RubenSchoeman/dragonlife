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

	# --- 3D part: caves (mirrors TerrainShape.sdf_with_height) ---------------
	var depth := _sub(h, y)
	var mask := _mul(_ss(h, 4.0, 20.0), _sub(1.0, _ss(depth, 120.0, 180.0)))
	var open := _mix(_ss(depth, 3.0, 12.0), 1.0, _ss(hill, 0.25, 0.45))
	var yq := _mul(y, TerrainShape.CAVE_Y_SQUASH)
	var a := _noise3(s.cave_a, x, yq, z)
	var b := _noise3(s.cave_b, x, yq, z)
	var dist := _n(VoxelGraphFunction.NODE_SQRT, [_add(_mul(a, a), _mul(b, b))])
	var tunnel := _mul(_sub(_mul(_mul(mask, open), TerrainShape.TUNNEL_RADIUS), dist), TerrainShape.TUNNEL_SCALE)
	var chamber := _sub(
			_mul(_sub(_noise3(s.cavern, x, yq, z), TerrainShape.CAVERN_THRESHOLD), TerrainShape.CAVERN_SCALE),
			_mul(_sub(1.0, _ss(depth, 6.0, 18.0)), 30.0))
	var cave := _sub(_max(tunnel, chamber), _mul(_sub(1.0, mask), TerrainShape.CAVE_OFF))
	_n(VoxelGraphFunction.NODE_OUTPUT_SDF, [_max(_sub(y, h), cave)])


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


func _mix(a: Variant, b: Variant, ratio: Variant) -> int:
	return _n(VoxelGraphFunction.NODE_MIX, [a, b, ratio])


## smoothstep(edge0, edge1, x)
func _ss(x: int, edge0: float, edge1: float) -> int:
	return _n(VoxelGraphFunction.NODE_SMOOTHSTEP, [x], {"edge0": edge0, "edge1": edge1})


func _noise2(noise: ZN_FastNoiseLite, x: int, z: int) -> int:
	return _n(VoxelGraphFunction.NODE_FAST_NOISE_2D, [x, z], {"noise": noise})


func _noise3(noise: ZN_FastNoiseLite, x: int, y: int, z: int) -> int:
	return _n(VoxelGraphFunction.NODE_FAST_NOISE_3D, [x, y, z], {"noise": noise})

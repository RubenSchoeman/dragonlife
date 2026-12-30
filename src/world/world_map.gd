class_name WorldMap
extends Node
## Keeps a coarse map of the land around a focus point (ground colour, cliff
## colour, surface height) in two textures that shaders read through global
## uniforms. Rebuilt on a worker thread when the focus moves far enough.
## Client only. See docs/design/world.md, "Terrain colour".

const SIZE := 256
const TEXEL := 32.0
const RECENTER_DISTANCE := 1024.0
const DEFAULT_GROUND := Color(0.33, 0.52, 0.25)
const DEFAULT_CLIFF := Color(0.42, 0.40, 0.38)

var shape: TerrainShape
## Optional; without it the whole map uses the default colours.
var biomes: BiomeSet
## Optional; the ancient trees painted on the terrain.
var trees: AncientTreeSites
## Biome id -> how wooded it is for fog, 0..1 (FogRules.woods; not named: 0).
var woods := {}

var _center := Vector2.INF
var _task := -1
var _ground_tex: ImageTexture
var _cliff_tex: ImageTexture
var _tree_tex: Array[ImageTexture] = []


func _init(p_shape: TerrainShape, p_biomes: BiomeSet = null) -> void:
	shape = p_shape
	biomes = p_biomes


## Call every frame with the camera position. The first call builds the map
## right away (blocking, ~0.1 s); later rebuilds happen in the background.
func update_focus(pos: Vector3) -> void:
	var focus := Vector2(pos.x, pos.z)
	if _center == Vector2.INF:
		var c := snap_center(focus)
		_apply(build_data(shape, biomes, c, _trees_near(c), woods))
	elif _task == -1 and focus.distance_to(_center) > RECENTER_DISTANCE:
		var c := snap_center(focus)
		_task = WorkerThreadPool.add_task(_build_in_thread.bind(c, _trees_near(c)))


func _exit_tree() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func center() -> Vector2:
	return _center


static func snap_center(focus: Vector2) -> Vector2:
	return (focus / TEXEL).round() * TEXEL


## The ancient trees on the map round `p_center` (worked out here, on the
## main thread, for `build_data`).
func _trees_near(p_center: Vector2) -> Array[AncientTreeSite]:
	if trees == null:
		return []
	return trees.near(Vector3(p_center.x, 0.0, p_center.y), SIZE * TEXEL * 0.75 + trees.max_reach)


## Builds the map data around `center`. Pure function, safe to run in a thread.
## Returns {center, ground, cliff, leaf, bark, info}: float RGBA arrays of
## SIZE*SIZE texels, colours in linear space; ground alpha holds the surface
## height and cliff alpha the biome's `cliff_start`; leaf, bark and info
## paint the ancient trees `p_trees` (see terrain.gdshader); info's red
## holds how wooded the land is (`p_woods`, for forest_fog.gdshader).
static func build_data(p_shape: TerrainShape, p_biomes: BiomeSet, p_center: Vector2,
		p_trees: Array[AncientTreeSite] = [], p_woods: Dictionary = {}) -> Dictionary:
	var ground := PackedFloat32Array()
	var cliff := PackedFloat32Array()
	ground.resize(SIZE * SIZE * 4)
	cliff.resize(SIZE * SIZE * 4)
	var wooded := PackedFloat32Array()
	wooded.resize(SIZE * SIZE)
	var default_ground := DEFAULT_GROUND.srgb_to_linear()
	var default_cliff := DEFAULT_CLIFF.srgb_to_linear()
	var origin := p_center - Vector2.ONE * (SIZE * TEXEL * 0.5)
	var i := 0
	for row in SIZE:
		var z := origin.y + (row + 0.5) * TEXEL
		for col in SIZE:
			var s := p_shape.sample(origin.x + (col + 0.5) * TEXEL, z)
			var g := default_ground
			var c := default_cliff
			var cliff_start := 0.65
			if p_biomes != null:
				var biome := p_biomes.classify(s[0], s[1], s[2], s[3])
				g = biome.ground_linear
				c = biome.cliff_linear
				cliff_start = biome.cliff_start
				wooded[i >> 2] = p_woods.get(biome.id, 0.0)
			ground[i] = g.r
			ground[i + 1] = g.g
			ground[i + 2] = g.b
			ground[i + 3] = s[0]
			cliff[i] = c.r
			cliff[i + 1] = c.g
			cliff[i + 2] = c.b
			cliff[i + 3] = cliff_start
			i += 4
	var out := {"center": p_center, "ground": ground, "cliff": cliff}
	out.merge(paint_trees(p_trees, origin))
	var info: PackedFloat32Array = out["info"]
	for k in SIZE * SIZE:
		info[k * 4] = wooded[k]
	out["info"] = info
	return out


## The leaf, bark and info arrays for `p_trees` on the map whose corner is
## `origin` (see terrain.gdshader). Each tree covers the texels within its
## reach (plus a texel); the nearest tree wins where two meet.
static func paint_trees(p_trees: Array[AncientTreeSite], origin: Vector2) -> Dictionary:
	var leaf := PackedFloat32Array()
	var bark := PackedFloat32Array()
	var info := PackedFloat32Array()
	leaf.resize(SIZE * SIZE * 4)
	bark.resize(SIZE * SIZE * 4)
	info.resize(SIZE * SIZE * 4)
	var best := PackedFloat32Array()
	best.resize(SIZE * SIZE)
	best.fill(INF)
	for t in p_trees:
		var def := t.def
		var reach := t.shape.reach + TEXEL
		var l := def.leaf_color.srgb_to_linear()
		var b := def.bark_color.srgb_to_linear()
		var lo := ((Vector2(t.foot.x, t.foot.z) - origin) / TEXEL - Vector2.ONE * (reach / TEXEL)).floor()
		var hi := ((Vector2(t.foot.x, t.foot.z) - origin) / TEXEL + Vector2.ONE * (reach / TEXEL)).ceil()
		for row in range(maxi(int(lo.y), 0), mini(int(hi.y) + 1, SIZE)):
			for col in range(maxi(int(lo.x), 0), mini(int(hi.x) + 1, SIZE)):
				var p := origin + Vector2(col + 0.5, row + 0.5) * TEXEL
				var d := p.distance_to(Vector2(t.foot.x, t.foot.z))
				var k := row * SIZE + col
				if d > reach or d >= best[k]:
					continue
				best[k] = d
				var i := k * 4
				leaf[i] = l.r
				leaf[i + 1] = l.g
				leaf[i + 2] = l.b
				leaf[i + 3] = 1.0
				bark[i] = b.r
				bark[i + 1] = b.g
				bark[i + 2] = b.b
				info[i + 1] = t.foot.y + 2.0
	return {"leaf": leaf, "bark": bark, "info": info}


func _build_in_thread(p_center: Vector2, p_trees: Array[AncientTreeSite]) -> void:
	_apply_timed.call_deferred(build_data(shape, biomes, p_center, p_trees, woods))


func _apply_timed(data: Dictionary) -> void:
	var t := Time.get_ticks_usec()
	_apply(data)
	PerfStats.since(&"later_world_map", t)


func _apply(data: Dictionary) -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_center = data["center"]
	var ground: PackedFloat32Array = data["ground"]
	var cliff: PackedFloat32Array = data["cliff"]
	_ground_tex = ImageTexture.create_from_image(
			Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBAF, ground.to_byte_array()))
	_cliff_tex = ImageTexture.create_from_image(
			Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBAF, cliff.to_byte_array()))
	var extent := SIZE * TEXEL
	var origin := _center - Vector2.ONE * (extent * 0.5)
	RenderingServer.global_shader_parameter_set(&"world_map_ground", _ground_tex)
	RenderingServer.global_shader_parameter_set(&"world_map_cliff", _cliff_tex)
	_tree_tex.clear()
	for key: String in ["leaf", "bark", "info"]:
		var arr: PackedFloat32Array = data[key]
		var tex := ImageTexture.create_from_image(
				Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBAF, arr.to_byte_array()))
		_tree_tex.append(tex)
		RenderingServer.global_shader_parameter_set(StringName("world_map_tree_" + key), tex)
	RenderingServer.global_shader_parameter_set(&"world_map_rect", Vector4(origin.x, origin.y, 1.0 / extent, 0.0))

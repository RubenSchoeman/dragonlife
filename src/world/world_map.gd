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

var _center := Vector2.INF
var _task := -1
var _ground_tex: ImageTexture
var _cliff_tex: ImageTexture


func _init(p_shape: TerrainShape, p_biomes: BiomeSet = null) -> void:
	shape = p_shape
	biomes = p_biomes


## Call every frame with the camera position. The first call builds the map
## right away (blocking, ~0.1 s); later rebuilds happen in the background.
func update_focus(pos: Vector3) -> void:
	var focus := Vector2(pos.x, pos.z)
	if _center == Vector2.INF:
		_apply(build_data(shape, biomes, snap_center(focus)))
	elif _task == -1 and focus.distance_to(_center) > RECENTER_DISTANCE:
		_task = WorkerThreadPool.add_task(_build_in_thread.bind(snap_center(focus)))


func _exit_tree() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func center() -> Vector2:
	return _center


static func snap_center(focus: Vector2) -> Vector2:
	return (focus / TEXEL).round() * TEXEL


## Builds the map data around `center`. Pure function, safe to run in a thread.
## Returns {center, ground, cliff}: two float RGBA arrays of SIZE*SIZE texels,
## colours in linear space; ground alpha holds the surface height and cliff
## alpha the biome's `cliff_start`.
static func build_data(p_shape: TerrainShape, p_biomes: BiomeSet, p_center: Vector2) -> Dictionary:
	var ground := PackedFloat32Array()
	var cliff := PackedFloat32Array()
	ground.resize(SIZE * SIZE * 4)
	cliff.resize(SIZE * SIZE * 4)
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
			ground[i] = g.r
			ground[i + 1] = g.g
			ground[i + 2] = g.b
			ground[i + 3] = s[0]
			cliff[i] = c.r
			cliff[i + 1] = c.g
			cliff[i + 2] = c.b
			cliff[i + 3] = cliff_start
			i += 4
	return {"center": p_center, "ground": ground, "cliff": cliff}


func _build_in_thread(p_center: Vector2) -> void:
	_apply.call_deferred(build_data(shape, biomes, p_center))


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
	RenderingServer.global_shader_parameter_set(&"world_map_rect", Vector4(origin.x, origin.y, 1.0 / extent, 0.0))

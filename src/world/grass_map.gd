class_name GrassMap
extends RefCounted
## Where grass grows round the camera, as three wrap-around textures the
## grass shader reads: data (ground height, density, blade height), root and
## tip colour. A texel every TEXEL m; the textures repeat every EXTENT m, so
## a world point always lands on the same texel and only new 64 m blocks
## are worked out (on worker threads) as the camera moves. Client only,
## nothing networked. See docs/design/grass.md, "The grass map".

const TEXEL := 2.0
const BLOCK := 64.0  # = FloraScatter.CELL, so the flora's exclusion lists fit
const BLOCK_TEXELS := 32
const SLOTS := 16  # blocks per side of the textures
const SIZE := SLOTS * BLOCK_TEXELS
const EXTENT := SIZE * TEXEL
## Blocks kept each way from the camera's block (< SLOTS / 2, so no two
## wanted blocks share a slot).
const REACH_BLOCKS := 7
const TILES_PER_BLOCK := 4  # per side (GrassRules.TILE = 16 m)
const TILE_TEXELS := BLOCK_TEXELS / TILES_PER_BLOCK
const MAX_TASKS := 6
const MAX_APPLIED_PER_FRAME := 2
## Frames between texture uploads while blocks keep arriving.
const UPLOAD_EVERY := 3
## WorldMap grid points round a block (per side) and their offset (m).
const LATTICE := 4
const MAP_HALF := WorldMap.TEXEL * 0.5
## Grass goes this close to a dug hole (m, as flora).
const DUG_MARGIN := 0.3

var shape: TerrainShape
var biomes: BiomeSet
## Optional (as FloraLayer): dug ground, castles, ancient trees, farms, roads.
var edit_log: EditLog
var castles: CastleSites
var trees: AncientTreeSites
var farms: FarmSites
var roads: RoadNet

var data_tex: ImageTexture
var root_tex: ImageTexture
var tip_tex: ImageTexture
## Bumped whenever blocks become ready or change (GrassLayer redraws).
var version := 0

var _data_img: Image
var _root_img: Image
var _tip_img: Image
## Ready blocks: Vector2i -> {raw, data, root, tip, tiles, hmin, hmax}.
var _blocks := {}
var _tasks := {}  # block -> WorkerThreadPool task id
var _queue: Array[Vector2i] = []
var _held: Array[Vector2i] = []  # waiting for roads to be routed
var _done: Array = []  # results waiting to be applied
var _focus := Vector2i(1 << 30, 0)
var _dirty := false
var _since_upload := 0


func _init(p_shape: TerrainShape, p_biomes: BiomeSet) -> void:
	shape = p_shape
	biomes = p_biomes
	_data_img = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBAF)
	_root_img = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	_tip_img = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	data_tex = ImageTexture.create_from_image(_data_img)
	root_tex = ImageTexture.create_from_image(_root_img)
	tip_tex = ImageTexture.create_from_image(_tip_img)


static func block_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / BLOCK), floori(z / BLOCK))


## Call every frame with the camera position.
func update(pos: Vector3) -> void:
	var b := block_of(pos.x, pos.z)
	if b != _focus:
		_focus = b
		_refresh_wanted()
	if not _held.is_empty() and Engine.get_process_frames() % 8 == 0:
		var held := _held
		_held = []
		for key in held:
			if _wanted(key):
				_queue.append(key)
	while not _queue.is_empty() and _tasks.size() < MAX_TASKS:
		var key: Vector2i = _queue.pop_back()
		if _wanted(key) and not _blocks.has(key) and not _tasks.has(key):
			if not _start(key):
				_held.append(key)
	for i in mini(_done.size(), MAX_APPLIED_PER_FRAME):
		var item: Array = _done.pop_front()
		_apply(item[0], item[1])
	_since_upload += 1
	if _dirty and (_since_upload >= UPLOAD_EVERY or _done.is_empty()):
		upload()


## Sends the changed textures to the GPU now.
func upload() -> void:
	if not _dirty:
		return
	data_tex.update(_data_img)
	root_tex.update(_root_img)
	tip_tex.update(_tip_img)
	_dirty = false
	_since_upload = 0


func is_ready(block: Vector2i) -> bool:
	return _blocks.has(block)


## A ready block: {tiles: PackedFloat32Array (densest texel of each 16 m tile,
## row by row), hmin, hmax} (ground heights), or {}.
func block_info(block: Vector2i) -> Dictionary:
	return _blocks.get(block, {})


## Every ready block's tiles for GrassLayer.list_tiles: block -> [tiles, hmin,
## hmax]. A copy: a worker may read it while blocks come, go and change.
func tile_blocks() -> Dictionary:
	var out := {}
	for b: Vector2i in _blocks:
		var info: Dictionary = _blocks[b]
		out[b] = [info["tiles"], info["hmin"], info["hmax"]]
	return out


func ready_count() -> int:
	return _blocks.size()


## True when every block in reach is worked out and uploaded.
func is_settled() -> bool:
	return _queue.is_empty() and _held.is_empty() and _tasks.is_empty() and _done.is_empty() and not _dirty


## Grass density (0..1) at the texel holding (x, z), or -1 when its block is
## not ready (tests, the console).
func density_at(x: float, z: float) -> float:
	var i := _texel_index(x, z)
	return -1.0 if i < 0 else float((_blocks[block_of(x, z)]["data"] as PackedFloat32Array)[i * 4 + 1])


## The ground height the grass stands on at the texel holding (x, z), or
## NAN when not ready.
func height_at(x: float, z: float) -> float:
	var i := _texel_index(x, z)
	return NAN if i < 0 else float((_blocks[block_of(x, z)]["data"] as PackedFloat32Array)[i * 4])


## Blade height (m) at the texel holding (x, z), or -1 when not ready.
func blade_height_at(x: float, z: float) -> float:
	var i := _texel_index(x, z)
	return -1.0 if i < 0 else float((_blocks[block_of(x, z)]["data"] as PackedFloat32Array)[i * 4 + 2])


func _texel_index(x: float, z: float) -> int:
	var b := block_of(x, z)
	if not _blocks.has(b):
		return -1
	var col := clampi(floori((x - b.x * BLOCK) / TEXEL), 0, BLOCK_TEXELS - 1)
	var row := clampi(floori((z - b.y * BLOCK) / TEXEL), 0, BLOCK_TEXELS - 1)
	return row * BLOCK_TEXELS + col


func shutdown() -> void:
	for key: Vector2i in _tasks:
		WorkerThreadPool.wait_for_task_completion(_tasks[key])
	_tasks.clear()
	_queue.clear()
	_held.clear()
	_done.clear()


func _wanted(b: Vector2i) -> bool:
	return maxi(absi(b.x - _focus.x), absi(b.y - _focus.y)) <= REACH_BLOCKS


func _refresh_wanted() -> void:
	for b: Vector2i in _blocks.keys():
		if not _wanted(b):
			_blocks.erase(b)
	_queue.clear()
	for dx in range(-REACH_BLOCKS, REACH_BLOCKS + 1):
		for dz in range(-REACH_BLOCKS, REACH_BLOCKS + 1):
			var b := _focus + Vector2i(dx, dz)
			if not _blocks.has(b) and not _tasks.has(b):
				_queue.append(b)
	var focus := _focus
	# Nearest last: the queue is popped from the back.
	_queue.sort_custom(func(a: Vector2i, c: Vector2i) -> bool:
		return (a - focus).length_squared() > (c - focus).length_squared())


func _start(b: Vector2i) -> bool:
	if not FloraScatter.routes_ready(roads, b):
		return false
	var on := FloraScatter.castles_for(castles, b)
	var on_farms := FloraScatter.farms_for(farms, b)
	var on_trees := FloraScatter.trees_for(trees, b)
	var rect := Rect2(Vector2(b) * BLOCK, Vector2(BLOCK, BLOCK))
	var road_bits := FloraScatter.road_segments(FloraScatter.roads_for(roads, b), rect)
	_tasks[b] = WorkerThreadPool.add_task(_build_in_thread.bind(b, on, on_farms, on_trees, road_bits))
	return true


func _build_in_thread(b: Vector2i, on: Array[CastleSite], on_farms: Array[FarmSite], on_trees: Array[AncientTreeSite],
		road_bits: PackedFloat32Array) -> void:
	var result := build_block(shape, biomes, b, on, on_farms, on_trees, road_bits)
	_on_built.call_deferred(b, result)


func _on_built(b: Vector2i, result: Dictionary) -> void:
	if not _tasks.has(b):
		return
	WorkerThreadPool.wait_for_task_completion(_tasks[b])
	_tasks.erase(b)
	if _wanted(b):
		_done.append([b, result])


## Works out block `b` (pure, safe on a worker thread). Returns {raw: RGBA
## floats per texel (height, density, blade height, 0), root, tip: RGBA8
## bytes (sRGB)}. Texel (col, row) samples the ground at its centre. The
## biome's grass (density, height, colours) is blended from the WorldMap's
## 32 m grid, as the terrain's ground colour is, so grass fades out where
## the ground turns from green to sand.
static func build_block(p_shape: TerrainShape, p_biomes: BiomeSet, b: Vector2i,
		on: Array[CastleSite] = [], on_farms: Array[FarmSite] = [], on_trees: Array[AncientTreeSite] = [],
		road_bits: PackedFloat32Array = PackedFloat32Array()) -> Dictionary:
	var n := BLOCK_TEXELS
	var side := n + 2  # heights with a margin of one texel, for slopes
	var origin := Vector2(b) * BLOCK
	var lat := _lattice(p_shape, p_biomes, origin)
	var noise := GrassRules.patch_noise(p_shape.world_seed)
	var heights := PackedFloat32Array()
	heights.resize(side * side)
	var mouths := PackedFloat32Array()
	mouths.resize(n * n)
	for r in side:
		var z := origin.y + (r - 0.5) * TEXEL
		for c in side:
			var x := origin.x + (c - 0.5) * TEXEL
			var s := p_shape.sample(x, z)
			heights[r * side + c] = s[0]
			if r >= 1 and r <= n and c >= 1 and c <= n:
				mouths[(r - 1) * n + (c - 1)] = s[4]
	var raw := PackedFloat32Array()
	raw.resize(n * n * 4)
	var root := PackedByteArray()
	root.resize(n * n * 4)
	var tip := PackedByteArray()
	tip.resize(n * n * 4)
	var l0: Vector2i = lat["first"]
	var grass: Array = lat["grass"]
	for row in n:
		var z := origin.y + (row + 0.5) * TEXEL
		var gz := (z - MAP_HALF) / WorldMap.TEXEL
		var jz := floori(gz) - l0.y
		var fz := gz - floorf(gz)
		for col in n:
			var i := row * n + col
			var k := (row + 1) * side + col + 1
			var h := heights[k]
			raw[i * 4] = h
			var x := origin.x + (col + 0.5) * TEXEL
			var gx := (x - MAP_HALF) / WorldMap.TEXEL
			var jx := floori(gx) - l0.x
			var fx := gx - floorf(gx)
			var g00: Array = grass[jz * LATTICE + jx]
			var g10: Array = grass[jz * LATTICE + jx + 1]
			var g01: Array = grass[(jz + 1) * LATTICE + jx]
			var g11: Array = grass[(jz + 1) * LATTICE + jx + 1]
			var w00 := (1.0 - fx) * (1.0 - fz)
			var w10 := fx * (1.0 - fz)
			var w01 := (1.0 - fx) * fz
			var w11 := fx * fz
			# Each grassy corner's density and height here (patches cut
			# from the noise at its own patch size), blended.
			var corners := [[g00, w00], [g10, w10], [g01, w01], [g11, w11]]
			var biome_density := 0.0
			var wsum := 0.0
			var height := 0.0
			var rc := Color(0, 0, 0, 0)
			var tc := Color(0, 0, 0, 0)
			for pair: Array in corners:
				var g: Array = pair[0]
				var w: float = pair[1]
				if w <= 0.0 or float(g[0]) <= 0.0:
					continue
				var dh := Vector2(g[0], g[1])
				var size: float = g[4]
				if size > 0.0:
					var inside := GrassRules.patch(noise.get_noise_2d(x / size, z / size), g[5])
					dh = GrassRules.patched(dh.x, dh.y, inside, g[6], g[7])
				biome_density += dh.x * w
				var wh := w * maxf(dh.x, 0.0001)
				wsum += wh
				height += dh.y * wh
				rc += (g[2] as Color) * wh
				tc += (g[3] as Color) * wh
			if biome_density <= 0.001:
				continue
			var dx := (heights[k + 1] - heights[k - 1]) / (2.0 * TEXEL)
			var dz := (heights[k + side] - heights[k - side]) / (2.0 * TEXEL)
			var density := GrassRules.texel_density(biome_density, sqrt(dx * dx + dz * dz), h)
			if density <= 0.0:
				continue
			if mouths[i] > 0.0 and p_shape.sdf_with_height(x, h - 1.5, z, h, mouths[i]) > 0.0:
				continue  # cave mouth
			if FloraScatter.is_blocked(on, on_farms, on_trees, road_bits, x, z):
				continue
			raw[i * 4 + 1] = density
			raw[i * 4 + 2] = height / wsum
			_put_color(root, i, rc / wsum)
			_put_color(tip, i, tc / wsum)
	return {"raw": raw, "root": root, "tip": tip}


## The biomes' grass at the WorldMap grid points round a block whose corner
## is `origin`: {first: grid index of the first point, grass: LATTICE ×
## LATTICE of [density, height, root colour, tip colour, patch size, patch
## cover, between density, between height]}. Grid point i
## lies at i × 32 + 16 m (WorldMap's texel centres).
static func _lattice(p_shape: TerrainShape, p_biomes: BiomeSet, origin: Vector2) -> Dictionary:
	var first := Vector2i(floori((origin.x - MAP_HALF) / WorldMap.TEXEL), floori((origin.y - MAP_HALF) / WorldMap.TEXEL))
	var grass := []
	for j in LATTICE:
		for i in LATTICE:
			var x := (first.x + i) * WorldMap.TEXEL + MAP_HALF
			var z := (first.y + j) * WorldMap.TEXEL + MAP_HALF
			var s := p_shape.sample(x, z)
			var biome := p_biomes.classify(s[0], s[1], s[2], s[3]) if p_biomes != null else null
			if biome == null or biome.grass_density <= 0.0:
				grass.append([0.0, 0.0, Color.BLACK, Color.BLACK, 0.0, 0.0, 0.0, 0.0])
			else:
				grass.append([biome.grass_density, biome.grass_height, biome.grass_color, biome.grass_tip_color,
						biome.grass_patch_size, biome.grass_patch_cover, biome.grass_between_density,
						biome.grass_between_height])
	return {"first": first, "grass": grass}


static func _put_color(bytes: PackedByteArray, i: int, c: Color) -> void:
	bytes[i * 4] = c.r8
	bytes[i * 4 + 1] = c.g8
	bytes[i * 4 + 2] = c.b8
	bytes[i * 4 + 3] = 255


func _apply(b: Vector2i, result: Dictionary) -> void:
	var info := {"raw": result["raw"], "root": result["root"], "tip": result["tip"]}
	_blocks[b] = info
	_finish(b, info)


## Masks the dug texels of block `b`, works out its tile stats and copies it
## into the textures.
func _finish(b: Vector2i, info: Dictionary) -> void:
	var data := _without_digs(b, info["raw"])
	info["data"] = data
	var n := BLOCK_TEXELS
	var tiles := PackedFloat32Array()
	tiles.resize(TILES_PER_BLOCK * TILES_PER_BLOCK)
	var hmin := INF
	var hmax := -INF
	for row in n:
		for col in n:
			var i := (row * n + col) * 4
			var t := (row / TILE_TEXELS) * TILES_PER_BLOCK + col / TILE_TEXELS
			tiles[t] = maxf(tiles[t], data[i + 1])
			hmin = minf(hmin, data[i])
			hmax = maxf(hmax, data[i])
	info["tiles"] = tiles
	info["hmin"] = hmin
	info["hmax"] = hmax
	var at := Vector2i(posmod(b.x, SLOTS), posmod(b.y, SLOTS)) * BLOCK_TEXELS
	var src := Rect2i(0, 0, n, n)
	_data_img.blit_rect(Image.create_from_data(n, n, false, Image.FORMAT_RGBAF, data.to_byte_array()), src, at)
	_root_img.blit_rect(Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, info["root"]), src, at)
	_tip_img.blit_rect(Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, info["tip"]), src, at)
	_dirty = true
	version += 1


func _without_digs(b: Vector2i, raw: PackedFloat32Array) -> PackedFloat32Array:
	if edit_log == null or edit_log.size() == 0:
		return raw
	var data := raw.duplicate()
	var origin := Vector2(b) * BLOCK
	for row in BLOCK_TEXELS:
		for col in BLOCK_TEXELS:
			var i := (row * BLOCK_TEXELS + col) * 4
			if data[i + 1] <= 0.0:
				continue
			var p := Vector3(origin.x + (col + 0.5) * TEXEL, data[i], origin.y + (row + 0.5) * TEXEL)
			if edit_log.is_dug(p, -DUG_MARGIN):
				data[i + 1] = 0.0
	return data


## A terrain edit landed: no grass on the ground it dug away.
func on_edit(op: DigOp) -> void:
	var box := op.bounds()
	var lo := block_of(box.position.x - TEXEL, box.position.z - TEXEL)
	var hi := block_of(box.end.x + TEXEL, box.end.z + TEXEL)
	for bx in range(lo.x, hi.x + 1):
		for bz in range(lo.y, hi.y + 1):
			var b := Vector2i(bx, bz)
			if _blocks.has(b):
				_finish(b, _blocks[b])

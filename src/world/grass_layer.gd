class_name GrassLayer
extends Node3D
## Draws grass round the camera (client only, nothing networked): 16 m tiles
## of blades from GrassMap, gathered into 128 m sectors with one MultiMesh
## per sector and detail level. The shader places, thins, sways and bends
## the blades; this node feeds it the wind and the dragons that push it.
## See docs/design/grass.md.

const SHADER := preload("res://src/world/shaders/grass.gdshader")
## Dragons join this group so the grass can find them on every machine.
const PUSHER_GROUP := &"grass_pushers"
const SECTOR := 128.0
## Draw range (m) at view distance 1, and the most the map allows.
const RANGE := 400.0
const MAX_RANGE := GrassMap.REACH_BLOCKS * GrassMap.BLOCK - 32.0
## The tile list is redone when the camera moves this far (m).
const REDO_DISTANCE := 6.0
## Blade width (m) where every blade is drawn.
const BLADE_WIDTH := 0.16
## Pushers ease in and out over this long (s): the grass springs back.
const PUSH_EASE := 0.4

var map: GrassMap
var wind: WindField
var shape: TerrainShape
var draw_range := RANGE

var _material: ShaderMaterial
var _meshes: Array[ArrayMesh] = []
var _nodes := {}  # Vector3i(sector x, sector z, level) -> MultiMeshInstance3D
## Node key -> the buffer it draws.
var _shown := {}
## The tile list being worked out on a worker thread (-1: none), and its result.
var _task := -1
var _listed := {}
var _last_cam := Vector3.INF
var _last_version := -1
var _time := 0.0
var _blades := 0
var _tiles := 0
## Per dragon (instance id): {pos, vel, strength, flap}.
var _push_state := {}
var _pushers: Array = []
var _enabled := true
var _range_scale := 1.0


func _init(p_shape: TerrainShape, p_biomes: BiomeSet) -> void:
	shape = p_shape
	map = GrassMap.new(p_shape, p_biomes)
	wind = WindField.new(p_shape.world_seed)
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"grass_data", map.data_tex)
	_material.set_shader_parameter(&"grass_root", map.root_tex)
	_material.set_shader_parameter(&"grass_tip", map.tip_tex)
	_material.set_shader_parameter(&"map_extent", GrassMap.EXTENT)
	_material.set_shader_parameter(&"near", GrassRules.NEAR)
	_material.set_shader_parameter(&"max_widen", GrassRules.MAX_WIDEN)
	_material.set_shader_parameter(&"far_fade", GrassRules.FAR_FADE)
	_material.set_shader_parameter(&"max_bend", GrassRules.MAX_BEND)
	_material.set_shader_parameter(&"blade_width", BLADE_WIDTH)
	_set_range()
	for level in GrassRules.LEVELS:
		_meshes.append(build_mesh(GrassRules.level_blades(level)))


## The first `count` blades of a tile as one mesh: three vertices a blade
## (root at y 0, in tile coordinates), UV = (side -1/1, 0 at the root; 0, 1
## at the tip), UV2 = (rank 0..1, random). The blades come in an R2
## low-discrepancy order, so every prefix is an even spread.
static func build_mesh(count: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	verts.resize(count * 3)
	uvs.resize(count * 3)
	uv2s.resize(count * 3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	const A1 := 0.7548776662466927
	const A2 := 0.5698402909980532
	var jitter := 0.35 / sqrt(float(GrassRules.TILE_BLADES))
	for i in count:
		var p := Vector2(fposmod(0.5 + A1 * (i + 1), 1.0), fposmod(0.5 + A2 * (i + 1), 1.0))
		p = (p + Vector2(rng.randf_range(-jitter, jitter), rng.randf_range(-jitter, jitter))).posmod(1.0)
		var root := Vector3(p.x * GrassRules.TILE, 0.0, p.y * GrassRules.TILE)
		var rank := float(i) / GrassRules.TILE_BLADES
		var rnd := rng.randf()
		for v in 3:
			verts[i * 3 + v] = root
			uv2s[i * 3 + v] = Vector2(rank, rnd)
		uvs[i * 3] = Vector2(-1.0, 0.0)
		uvs[i * 3 + 1] = Vector2(1.0, 0.0)
		uvs[i * 3 + 2] = Vector2(0.0, 1.0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The view distance option: grass is drawn `scale` times as far (capped).
func set_range_scale(scale: float) -> void:
	_range_scale = scale
	_set_range()


func set_draw_range(metres: float) -> void:
	draw_range = clampf(metres, 20.0, MAX_RANGE)
	_material.set_shader_parameter(&"draw_range", draw_range)
	_last_cam = Vector3.INF


## Whether the tile list no longer fits the camera or the map.
func _tiles_stale(cam: Vector3) -> bool:
	return map.version != _last_version or _last_cam == Vector3.INF or cam.distance_to(_last_cam) > REDO_DISTANCE


func _set_range() -> void:
	set_draw_range(RANGE * _range_scale)


func set_enabled(on: bool) -> void:
	_enabled = on
	visible = on
	_last_cam = Vector3.INF


func is_enabled() -> bool:
	return _enabled


## Call every frame with the camera position.
func update_focus(cam: Vector3, delta: float) -> void:
	if not _enabled:
		return
	var t := Time.get_ticks_usec()
	_time += delta
	map.update(cam)
	PerfStats.since(&"grass_map", t)
	var t_tiles := Time.get_ticks_usec()
	if _task != -1 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_show_tiles(_listed)
		_listed = {}
	if _task == -1 and _tiles_stale(cam):
		_last_version = map.version
		_last_cam = cam
		_start_tiles(cam)
	PerfStats.since(&"grass_tiles", t_tiles)
	var w := wind.at(_time)
	_material.set_shader_parameter(&"wind", w)
	_material.set_shader_parameter(&"wind_time", _time)
	_update_pushers(cam, delta)
	PerfStats.since(&"grass", t)


## Starts working out the tile list round `cam` on a worker thread (it takes
## 6-8 ms); `_show_tiles` draws it a few frames later.
func _start_tiles(cam: Vector3) -> void:
	var blocks := map.tile_blocks()
	var reach := draw_range
	_task = WorkerThreadPool.add_task(func() -> void: _listed = list_tiles(blocks, cam, reach), true, "grass tiles")


## The tiles to draw round `cam`, out to `reach` m, from GrassMap.tile_blocks()
## (pure, safe on a worker thread): {lists: Vector3i(sector x, sector z, level)
## -> MultiMesh buffer, heights: sector -> Vector2(lowest, highest ground),
## blades, tiles}.
static func list_tiles(blocks: Dictionary, cam: Vector3, reach: float) -> Dictionary:
	var lists := {}
	var heights := {}
	var tile := GrassRules.TILE
	var blades := 0
	var count := 0
	for b: Vector2i in blocks:
		var info: Array = blocks[b]
		var tiles: PackedFloat32Array = info[0]
		var hmin: float = info[1]
		var hmax: float = info[2]
		var dy := maxf(maxf(cam.y - hmax, hmin - cam.y), 0.0)
		for ti in tiles.size():
			if tiles[ti] <= 0.0:
				continue
			var corner := Vector2(b.x * GrassMap.BLOCK + (ti % GrassMap.TILES_PER_BLOCK) * tile,
					b.y * GrassMap.BLOCK + (ti / GrassMap.TILES_PER_BLOCK) * tile)
			var nx := clampf(cam.x, corner.x, corner.x + tile) - cam.x
			var nz := clampf(cam.z, corner.y, corner.y + tile) - cam.z
			var nearest := sqrt(nx * nx + nz * nz + dy * dy)
			if nearest > reach:
				continue
			var level := GrassRules.level_for(nearest)
			var sector := Vector2i(floori(corner.x / SECTOR), floori(corner.y / SECTOR))
			var key := Vector3i(sector.x, sector.y, level)
			var buf: PackedFloat32Array = lists.get(key, PackedFloat32Array())
			var ox := corner.x - sector.x * SECTOR
			var oz := corner.y - sector.y * SECTOR
			buf.append_array([1.0, 0.0, 0.0, ox, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, oz])
			lists[key] = buf
			var hs: Vector2 = heights.get(sector, Vector2(INF, -INF))
			heights[sector] = Vector2(minf(hs.x, hmin), maxf(hs.y, hmax))
			count += 1
			blades += int(GrassRules.level_blades(level) * minf(GrassRules.keep(nearest) * 1.3, 1.0))
	return {"lists": lists, "heights": heights, "blades": blades, "tiles": count}


## Draws a tile list: only sectors whose tiles changed are sent to the card.
func _show_tiles(listed: Dictionary) -> void:
	var lists: Dictionary = listed["lists"]
	var heights: Dictionary = listed["heights"]
	_blades = listed["blades"]
	_tiles = listed["tiles"]
	for key: Vector3i in _nodes.keys():
		if not lists.has(key):
			(_nodes[key] as Node).queue_free()
			_nodes.erase(key)
			_shown.erase(key)
	for key: Vector3i in lists:
		var buf: PackedFloat32Array = lists[key]
		var node: MultiMeshInstance3D = _nodes.get(key)
		if node == null:
			node = MultiMeshInstance3D.new()
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = _meshes[key.z]
			node.multimesh = mm
			node.material_override = _material
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.position = Vector3(key.x * SECTOR, 0.0, key.y * SECTOR)
			add_child(node)
			_nodes[key] = node
		var hs: Vector2 = heights[Vector2i(key.x, key.y)]
		var box := AABB(Vector3(-2.0, hs.x - 2.0, -2.0), Vector3(SECTOR + 4.0, hs.y - hs.x + 6.0, SECTOR + 4.0))
		if node.custom_aabb != box:
			node.custom_aabb = box
		if _shown.get(key) == buf:
			continue
		_shown[key] = buf
		var count := buf.size() / 12
		if node.multimesh.instance_count != count:
			node.multimesh.instance_count = count
		node.multimesh.buffer = buf


## Dragons near the ground round the camera push the grass (GrassRules.push).
func _update_pushers(cam: Vector3, delta: float) -> void:
	var seen := {}
	var found: Array = []
	var ease_step := delta / PUSH_EASE
	for n: Node in get_tree().get_nodes_in_group(PUSHER_GROUP):
		var d := n as Dragon
		if d == null or not d.is_inside_tree() or d.def == null:
			continue
		var pos := d.get_global_transform_interpolated().origin
		if pos.distance_to(cam) > GrassRules.PUSH_RANGE:
			continue
		var id := d.get_instance_id()
		seen[id] = true
		var st: Dictionary = _push_state.get(id, {})
		if st.is_empty():
			st = {"pos": pos, "vel": Vector3.ZERO, "strength": 0.0, "flap": 0.0}
		if delta > 0.0:
			var v := (pos - (st["pos"] as Vector3)) / delta
			if v.length() > 200.0:
				v = Vector3.ZERO  # a teleport
			st["vel"] = (st["vel"] as Vector3).lerp(v, clampf(delta * 8.0, 0.0, 1.0))
		st["pos"] = pos
		var k := d.def.model_scale
		var length := (d.def.body_length + d.def.neck_length * 0.5) * k
		var wingspan := 2.2 * d.def.wing_length * k
		var anim := d.model.animator if d.model != null else null
		var flap := anim.flap_amount() if anim != null and not d.is_dead() else 0.0
		var phase := anim.flap_phase() if anim != null else 0.0
		var ground := shape.height_at(pos.x, pos.z)
		var p := GrassRules.push(pos, st["vel"], ground, length, wingspan, flap, phase)
		var want_s: float = p.get("strength", 0.0)
		var want_f: float = p.get("flap", 0.0)
		st["strength"] = move_toward(st["strength"], want_s, ease_step)
		st["flap"] = move_toward(st["flap"], want_f, ease_step * 2.0)
		_push_state[id] = st
		if float(st["strength"]) < 0.01 and float(st["flap"]) < 0.01:
			continue
		if p.is_empty():
			# Easing out: keep the last shape where the dragon is.
			p = GrassRules.push(Vector3(pos.x, ground, pos.z), Vector3.ZERO, ground, length, wingspan, 1.0, phase)
		p["strength"] = st["strength"]
		p["flap"] = st["flap"]
		p["cam"] = pos.distance_squared_to(cam)
		found.append(p)
	for id: int in _push_state.keys():
		if not seen.has(id):
			_push_state.erase(id)
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["cam"] < b["cam"])
	if found.size() > GrassRules.MAX_PUSHERS:
		found.resize(GrassRules.MAX_PUSHERS)
	if found.is_empty() and _pushers.is_empty():
		return  # nothing pushed last frame either
	_pushers = found
	var pa := PackedVector4Array()
	var pb := PackedVector4Array()
	var pc := PackedVector4Array()
	pa.resize(GrassRules.MAX_PUSHERS)
	pb.resize(GrassRules.MAX_PUSHERS)
	pc.resize(GrassRules.MAX_PUSHERS)
	for i in found.size():
		var p: Dictionary = found[i]
		var at: Vector3 = p["at"]
		var dir: Vector2 = p["dir"]
		pa[i] = Vector4(at.x, at.y, at.z, p["radius"])
		pb[i] = Vector4(dir.x, dir.y, p["strength"], p["flap"])
		pc[i] = Vector4(p["flap_radius"], p["phase"], 0.0, 0.0)
	_material.set_shader_parameter(&"push_count", found.size())
	_material.set_shader_parameter(&"push_a", pa)
	_material.set_shader_parameter(&"push_b", pb)
	_material.set_shader_parameter(&"push_c", pc)


## The pushers sent to the shader this frame (tests, the console).
func pushers() -> Array:
	return _pushers


## Blades drawn about (an estimate from the tiles' levels), and tiles.
func blade_estimate() -> int:
	return _blades


func tile_count() -> int:
	return _tiles


func node_count() -> int:
	return _nodes.size()


func stats() -> String:
	return "grass %s: %d tiles in %d draws, ~%d blades, range %.0f m, %d blocks ready%s, %d pushers, wind %.2f" % [
			"on" if _enabled else "off", _tiles, _nodes.size(), _blades, draw_range, map.ready_count(),
			"" if map.is_settled() else " (loading)", _pushers.size(), wind.at(_time).length()]


func is_settled() -> bool:
	return map.is_settled() and _task == -1 and map.version == _last_version


func _exit_tree() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	map.shutdown()

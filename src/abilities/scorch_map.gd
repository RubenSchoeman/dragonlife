class_name ScorchMap
extends RefCounted
## The charred ground a client draws (owner request 2026-12-27): the
## server's scars (FireField.scars) painted into a float texture round the
## camera, read by the terrain (black ash) and grass (burnt away, growing
## back) shaders through the global uniforms `scorch_map`, `scorch_rect` and
## `scorch_time` (scorch.gdshaderinc). A texel holds (cover, cover x game
## seconds it burnt), so the shader works out each texel's age and fades it
## itself: nothing is repainted as scars age. New scars are painted on top;
## the whole map is repainted only when the camera has moved far.
## See docs/design/abilities.md, "Charred ground".

## Texels a side and metres a texel (1024 m, as the grass map).
const SIZE := 512
const TEXEL := 2.0
## The map is re-centred when the camera is this far from its middle (m).
const RECENTRE := 192.0
## Map corners snap to this (m), so a repaint lands on the same texels.
const SNAP := 64.0

## Scars as the server sent them: x, z, radius, game seconds; four floats each.
var records := PackedFloat32Array()
## Game seconds a scar lasts.
var life := 3600.0
## World x, z of the map's corner.
var origin := Vector2(INF, INF)
## Repaints so far (tests).
var repaints := 0
var _data := PackedFloat32Array()  # per texel: cover, cover x burn time (the texture)
var _time := PackedFloat32Array()  # per texel: burn time
var _painted := {}  # Vector3(x, z, r) -> game seconds painted
var _image: Image
var _tex: ImageTexture
var _dirty := false


func _init() -> void:
	_data.resize(SIZE * SIZE * 2)
	_time.resize(SIZE * SIZE)
	_image = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGF)
	_tex = ImageTexture.create_from_image(_image)
	RenderingServer.global_shader_parameter_set(&"scorch_map", _tex)
	RenderingServer.global_shader_parameter_set(&"scorch_rect", Vector4(0.0, 0.0, 1.0 / (SIZE * TEXEL), 0.0))


## New scar list from the server (paints what is new or burnt again).
func set_scars(p_records: PackedFloat32Array, p_life: float) -> void:
	records = p_records
	life = maxf(p_life, 1.0)
	if origin.x == INF:
		return
	if records.is_empty() and not _painted.is_empty():
		_clear()
		_dirty = true
		return
	for i in range(0, records.size() - 3, 4):
		var key := Vector3(records[i], records[i + 1], records[i + 2])
		var t := records[i + 3]
		if float(_painted.get(key, -INF)) < t:
			_paint(records[i], records[i + 1], records[i + 2], t)
			_painted[key] = t
			_dirty = true


## Each frame: follows the camera at `cam` and sends the game time; uploads
## the texture when something was painted.
func update(cam: Vector3, game_now: float) -> void:
	RenderingServer.global_shader_parameter_set(&"scorch_time", Vector4(game_now, life, 0.0, 0.0))
	var half := SIZE * TEXEL * 0.5
	if origin.x == INF or absf(cam.x - (origin.x + half)) > RECENTRE or absf(cam.z - (origin.y + half)) > RECENTRE:
		origin = Vector2(snappedf(cam.x - half, SNAP), snappedf(cam.z - half, SNAP))
		RenderingServer.global_shader_parameter_set(&"scorch_rect", Vector4(origin.x, origin.y, 1.0 / (SIZE * TEXEL), 0.0))
		_repaint()
	if _dirty:
		_dirty = false
		_image.set_data(SIZE, SIZE, false, Image.FORMAT_RGF, _data.to_byte_array())
		_tex.update(_image)


## Cover (0..1) and game seconds burnt at world x, z as painted (tests).
func sample(x: float, z: float) -> Vector2:
	var tx := floori((x - origin.x) / TEXEL)
	var tz := floori((z - origin.y) / TEXEL)
	if origin.x == INF or tx < 0 or tz < 0 or tx >= SIZE or tz >= SIZE:
		return Vector2.ZERO
	var i := tz * SIZE + tx
	return Vector2(_data[i * 2], _time[i])


func _clear() -> void:
	_data.fill(0.0)
	_time.fill(0.0)
	_painted.clear()


func _repaint() -> void:
	_clear()
	repaints += 1
	for i in range(0, records.size() - 3, 4):
		_paint(records[i], records[i + 1], records[i + 2], records[i + 3])
		_painted[Vector3(records[i], records[i + 1], records[i + 2])] = records[i + 3]
	_dirty = true


## Paints one scar: cover falls off over the last texel of its radius; where
## it overlaps an older scar the newer burn time wins.
func _paint(x: float, z: float, r: float, t: float) -> void:
	var lo_x := maxi(floori((x - r - origin.x) / TEXEL), 0)
	var hi_x := mini(floori((x + r - origin.x) / TEXEL), SIZE - 1)
	var lo_z := maxi(floori((z - r - origin.y) / TEXEL), 0)
	var hi_z := mini(floori((z + r - origin.y) / TEXEL), SIZE - 1)
	for tz in range(lo_z, hi_z + 1):
		var cz := origin.y + (tz + 0.5) * TEXEL - z
		for tx in range(lo_x, hi_x + 1):
			var cx := origin.x + (tx + 0.5) * TEXEL - x
			var c := clampf((r - sqrt(cx * cx + cz * cz)) / TEXEL + 0.5, 0.0, 1.0)
			if c <= 0.0:
				continue
			var i := tz * SIZE + tx
			var cover := _data[i * 2]
			if t >= _time[i]:
				_time[i] = t
				cover = maxf(cover, c)
			elif c > cover:
				cover = c
			_data[i * 2] = cover
			_data[i * 2 + 1] = cover * _time[i]

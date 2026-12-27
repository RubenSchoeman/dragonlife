class_name CloudField
extends RefCounted
## Where the clouds are, from the seed (plain, unit-tested; visual only,
## nothing networked or saved). The sky is a grid of CELL_SIZE cells in drift
## space, each holding at most one cloud whose kind is picked by the kinds'
## weights; a slow noise sets the cover, so some regions are clear and some
## overcast. The whole field drifts with the prevailing wind. Every peer
## shares the clock, so every peer sees the same sky.
## See docs/design/clouds.md.

const CELL_SIZE := 1600.0
## Speed of the drift along the prevailing wind (m per in-game second).
const DRIFT_SPEED := 15.0
## Width (m) of the cover noise's features.
const COVER_SCALE := 9000.0
## Chance of an empty cell at full cover, as a weight against the kinds'.
const CLEAR_WEIGHT := 1.5

var world_seed := 1
## Multiplier on the cover (debug `clouds cover <x>`): 0 = clear sky.
var cover_scale := 1.0
## The weather's cover and kind weights (null: none).
var weather: WeatherMix
var _defs: Array[CloudDef] = []
var _wind_angle := 0.0
var _noise := FastNoiseLite.new()


func _init(p_seed: int, defs: Array, wind: WindField = null) -> void:
	world_seed = p_seed
	for d: CloudDef in defs:
		_defs.append(d)
	_wind_angle = (wind if wind != null else WindField.new(p_seed)).prevailing()
	_noise.seed = hash(p_seed * 31 + 977)
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0 / COVER_SCALE
	_noise.fractal_octaves = 2


func kinds() -> Array[CloudDef]:
	return _defs


## How far the field has drifted after `seconds` of in-game time (x, z).
func drift(seconds: float) -> Vector2:
	return Vector2.from_angle(_wind_angle) * DRIFT_SPEED * seconds


## The direction (rad, round y as Vector2(x, z)) the clouds move.
func wind_angle() -> float:
	return _wind_angle


## Cloud cover 0..1 at drift-space point x, z (before cover_scale).
func cover_at(x: float, z: float) -> float:
	return clampf(0.55 + 0.75 * _noise.get_noise_2d(x, z), 0.0, 1.0)


func _weight(d: CloudDef) -> float:
	return d.weight * (weather.kind(d.id) if weather != null else 1.0)


static func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL_SIZE), floori(z / CELL_SIZE))


## The cells whose middle is within `radius` of drift-space point x, z.
func cells_near(x: float, z: float, radius: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var c := cell_of(x, z)
	var n := ceili(radius / CELL_SIZE) + 1
	var here := Vector2(x, z)
	for dz in range(-n, n + 1):
		for dx in range(-n, n + 1):
			var cell := c + Vector2i(dx, dz)
			var mid := (Vector2(cell) + Vector2(0.5, 0.5)) * CELL_SIZE
			if mid.distance_to(here) <= radius:
				out.append(cell)
	return out


## The cloud of a cell, or null when the cell is clear. Blobs not filled.
func spec_at(cell: Vector2i) -> CloudSpec:
	var mid := (Vector2(cell) + Vector2(0.5, 0.5)) * CELL_SIZE
	var cover := cover_at(mid.x, mid.y) * cover_scale * (weather.cover if weather != null else 1.0)
	if cover <= 0.0 or _defs.is_empty():
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(cell.x, cell.y, world_seed))
	var total := 0.0
	for d in _defs:
		if cover >= d.min_cover:
			total += _weight(d) * cover
	var pick := rng.randf() * (total + CLEAR_WEIGHT)
	var def: CloudDef = null
	for d in _defs:
		if cover < d.min_cover:
			continue
		pick -= _weight(d) * cover
		if pick < 0.0:
			def = d
			break
	if def == null:
		return null
	var s := CloudSpec.new()
	s.cell = cell
	s.def = def
	s.width = rng.randf_range(def.width.x, def.width.y)
	s.depth = s.width * def.depth_ratio * rng.randf_range(0.85, 1.15)
	s.tall = rng.randf_range(def.tall.x, def.tall.y)
	var slack := maxf(0.0, CELL_SIZE - s.width * 0.6) * 0.5
	s.center = Vector3(mid.x + rng.randf_range(-slack, slack), rng.randf_range(def.base_height.x, def.base_height.y),
			mid.y + rng.randf_range(-slack, slack))
	# Streaks lie along the wind; other kinds any way round.
	s.yaw = -_wind_angle + rng.randf_range(-0.2, 0.2) if def.shape == &"streaks" else rng.randf() * TAU
	s.shape_seed = rng.randi()
	s.wind_angle = _wind_angle
	return s

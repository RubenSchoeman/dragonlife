class_name StormWind
extends RefCounted
## A storm's wind at a point and moment (plain, unit-tested): a push along
## the way the storm travels, noise gusts sideways and noise bumps up and
## down, all times the storm's strength there and the world ratio
## `storm_wind`. A pure function of the storm state, the point and the
## clock (noise from the storm's seed), so a client predicting its flight
## and the server checking it work out the same wind. Dragon adds it to a
## flier's velocity. See docs/design/storms.md, "Wind and turbulence".

## The noise is mostly within ±0.6: this brings gusts and bumps near their
## full size often (each is clamped to it).
const GUST_GAIN := 1.6
const UP_GAIN := 1.8

static var _noises := {}  # storm seed -> FastNoiseLite


static func _noise(storm_seed: int) -> FastNoiseLite:
	var n: FastNoiseLite = _noises.get(storm_seed)
	if n == null:
		if _noises.size() > 8:
			_noises.clear()
		n = FastNoiseLite.new()
		n.seed = storm_seed
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
		n.frequency = 1.0
		_noises[storm_seed] = n
	return n


## The wind (m/s) at world point `p` at clock `t`; zero outside the storm.
static func at(s: StormState, p: Vector3, t: float, ratio: float = 1.0) -> Vector3:
	if ratio <= 0.0 or s == null or not s.is_on(t):
		return Vector3.ZERO
	var k := s.strength_at(Vector2(p.x, p.z), t)
	if k <= 0.0:
		return Vector3.ZERO
	var d := s.def
	var n := _noise(s.storm_seed)
	# The gusts travel with the storm.
	var l := s.to_local(Vector2(p.x, p.z), t) / d.gust_scale
	var y := p.y / d.gust_scale
	var tt := t * d.gust_rate
	var g := Vector2(n.get_noise_3d(l.x, y, tt), n.get_noise_3d(l.y + 31.7, y + 11.3, tt + 57.1)) * GUST_GAIN
	if g.length() > 1.0:
		g = g.normalized()
	var dir := s.direction()
	var side := Vector2(-dir.y, dir.x)
	var flat := dir * d.push + (dir * g.x + side * g.y) * d.gust
	var up := clampf(n.get_noise_3d(l.x + 73.9, y - 19.1, tt + 113.0) * UP_GAIN, -1.0, 1.0) * d.updraft
	return Vector3(flat.x, up, flat.y) * k * ratio


## The fastest the wind of `def` blows (m/s) with `ratio`.
static func max_speed(def: StormDef, ratio: float = 1.0) -> float:
	if def == null:
		return 0.0
	return (def.push + def.gust + def.updraft) * maxf(ratio, 0.0)


## The fastest it lifts (m/s) with `ratio`.
static func max_updraft(def: StormDef, ratio: float = 1.0) -> float:
	if def == null:
		return 0.0
	return def.updraft * maxf(ratio, 0.0)

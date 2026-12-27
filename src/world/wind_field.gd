class_name WindField
extends RefCounted
## A simple deterministic wind for a seed (plain, unit-tested; visual only,
## nothing networked). The direction wanders slowly round a prevailing one
## picked from the seed and the strength rises and falls. grass.gdshader
## adds travelling gusts with `gust`'s formula: change both together.
## See docs/design/grass.md, "Wind".

const STRENGTH_MIN := 0.15
const STRENGTH_MAX := 0.65
## Gust wavelengths (m) and speed (m/s) along the wind.
const GUST_A := 40.0
const GUST_B := 17.0
const GUST_SPEED := 6.0

var world_seed := 1
var _prevailing := 0.0
var _phase := 0.0


func _init(p_seed: int = 1) -> void:
	world_seed = p_seed
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(p_seed * 7919 + 101)
	_prevailing = rng.randf() * TAU
	_phase = rng.randf() * 1000.0


## The direction (rad) the wind blows round on average.
func prevailing() -> float:
	return _prevailing


## Wind direction at time `t` (s): an angle (rad) round the prevailing one.
func angle(t: float) -> float:
	var u := t + _phase
	return _prevailing + 0.6 * sin(u / 173.0) + 0.25 * sin(u / 61.0 + 1.3)


## Wind strength at time `t`, STRENGTH_MIN..STRENGTH_MAX.
func strength(t: float) -> float:
	var u := t + _phase
	var s := 0.5 + 0.3 * sin(u / 47.0) + 0.2 * sin(u / 13.0 + 2.1)  # 0..1
	return lerpf(STRENGTH_MIN, STRENGTH_MAX, clampf(s, 0.0, 1.0))


## The wind as a horizontal vector (x, z) whose length is the strength.
func at(t: float) -> Vector2:
	return Vector2.from_angle(angle(t)) * strength(t)


## The gust factor (0..1.5) at ground point `p` (x, z) and time `t` for
## wind `w`: long waves running along it. Same formula as grass.gdshader.
static func gust(w: Vector2, p: Vector2, t: float) -> float:
	var dir := w.normalized() if w.length() > 0.0001 else Vector2.RIGHT
	var along := p.dot(dir)
	var a := sin(TAU * (along - t * GUST_SPEED) / GUST_A) * 0.5 + 0.5
	var b := sin(TAU * (along - t * GUST_SPEED * 1.3) / GUST_B + 1.7) * 0.5 + 0.5
	return 0.35 + a * 0.8 + b * 0.35

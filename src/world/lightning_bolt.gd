class_name LightningBolt
extends RefCounted
## A lightning bolt's shape from its seed (plain, unit-tested; LightningView
## draws it): a jagged main channel from the cloud base down to the strike
## point, and a few forks that branch off it and die out in the air. The
## same seed gives the same bolt on every machine. See docs/design/storms.md.

## Height (m above the strike point) the bolt starts at, at most.
const TOP := 450.0
const SEGMENTS := 26
## Sideways jag of a segment as a share of its length.
const JAG := 0.45
const FORKS := Vector2i(3, 6)


## Polylines in world space: [0] the main channel from the top to `at`,
## then the forks. `top_y`: the cloud base's height (m above sea level).
static func points(bolt_seed: int, at: Vector3, top_y: float) -> Array[PackedVector3Array]:
	var rng := RandomNumberGenerator.new()
	rng.seed = bolt_seed
	var top := Vector3(at.x + rng.randf_range(-60.0, 60.0), maxf(top_y, at.y + 80.0), at.z + rng.randf_range(-60.0, 60.0))
	var main := _channel(rng, top, at, SEGMENTS)
	var out: Array[PackedVector3Array] = [main]
	for i in rng.randi_range(FORKS.x, FORKS.y):
		var from_i := rng.randi_range(2, SEGMENTS * 2 / 3)
		var start := main[from_i]
		var drop := (main[0].y - at.y) * rng.randf_range(0.12, 0.35)
		var away := Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * drop * rng.randf_range(0.4, 0.9)
		out.append(_channel(rng, start, start + away + Vector3.DOWN * drop, rng.randi_range(5, 9)))
	return out


## A jagged line of `n` segments from `a` to `b` (both ends exact).
static func _channel(rng: RandomNumberGenerator, a: Vector3, b: Vector3, n: int) -> PackedVector3Array:
	var line := PackedVector3Array()
	var step := a.distance_to(b) / n
	var side := Vector3.ZERO
	for i in n + 1:
		var t := float(i) / n
		var p := a.lerp(b, t)
		if i > 0 and i < n:
			side = side * 0.5 + Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.3, 0.3), rng.randf_range(-1.0, 1.0)) * step * JAG
			p += side * sin(t * PI)
		line.append(p)
	return line

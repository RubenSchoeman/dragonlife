class_name FireLightRules
extends RefCounted
## Where fires light up the dark (client). Fires close together share one
## light; only the few clusters nearest the camera get one, so a forest fire
## of hundreds of flames costs at most MAX_LIGHTS shadowless lights. Plain
## rules, no scene tree. See docs/design/abilities.md, "Wildfire".

## Lights at most, clusters this far from the camera at most (m), fires this
## close to a cluster's first fire join it (m).
const MAX_LIGHTS := 8
const MAX_DISTANCE := 160.0
const CLUSTER := 10.0
## Light energy at full darkness for one burning tree, and its range (m);
## bigger clusters reach further, up to MAX_RANGE.
const ENERGY := 2.2
const BASE_RANGE := 9.0
const RANGE_PER_WEIGHT := 4.0
const MAX_RANGE := 30.0
## Darkness (1 - daylight) below which fires light nothing.
const MIN_DARKNESS := 0.05
const COLOR := Color(1.0, 0.55, 0.2)


## How much light a fire gives: a burning tree 1, a bush or burning ground less.
static func weight(spot: FireSpot) -> float:
	if not spot.is_plant():
		return 0.5
	return clampf(spot.height / 6.0, 0.3, 1.5)


## Where a fire's light sits: in the middle of its flames.
static func light_point(spot: FireSpot) -> Vector3:
	return spot.position + Vector3.UP * minf(spot.height * 0.45, 4.0)


## The lights for `fires` (FireSpots) seen from `eye`: up to `max_lights`
## Vector4(x, y, z, weight), nearest first. Fires within CLUSTER m of a
## cluster's first fire join it (the light sits at their weighted middle).
static func pick(fires: Array, eye: Vector3, max_lights: int = MAX_LIGHTS, max_distance: float = MAX_DISTANCE) -> Array[Vector4]:
	var near: Array = []
	for s: FireSpot in fires:
		var d := s.position.distance_squared_to(eye)
		if d <= max_distance * max_distance:
			near.append([d, s])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var heads: Array[Vector3] = []
	var sums: Array[Vector4] = []  # weighted point sum and total weight
	for e: Array in near:
		var s: FireSpot = e[1]
		var w := weight(s)
		var p := light_point(s)
		var joined := false
		for i in heads.size():
			if heads[i].distance_squared_to(s.position) <= CLUSTER * CLUSTER:
				sums[i] += Vector4(p.x * w, p.y * w, p.z * w, w)
				joined = true
				break
		if not joined:
			if heads.size() >= max_lights:
				continue  # the nearest clusters have every light
			heads.append(s.position)
			sums.append(Vector4(p.x * w, p.y * w, p.z * w, w))
	var out: Array[Vector4] = []
	for v in sums:
		out.append(Vector4(v.x / v.w, v.y / v.w, v.z / v.w, v.w))
	return out


## Range of a light of total `w` (m).
static func light_range(w: float) -> float:
	return minf(BASE_RANGE + RANGE_PER_WEIGHT * sqrt(w) * 2.0, MAX_RANGE)


## Energy of a light of total `w` at `darkness` (0 day .. 1 night), before
## flicker. 0 in daylight.
static func energy(w: float, darkness: float) -> float:
	if darkness < MIN_DARKNESS:
		return 0.0
	return ENERGY * sqrt(w) * smoothstep(MIN_DARKNESS, 0.6, darkness)

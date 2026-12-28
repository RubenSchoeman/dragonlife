class_name CaveRules
extends RefCounted
## How far in a cave a point is (0 outside .. 1 deep in), from its depth under
## the land's surface, the enclosure round it and how much of the sky it can
## reach. Plain class; `CaveSense` measures it at the camera and the sky rig,
## the ambience and the dragons' glow use it. See docs/design/caves.md.

## Deeper than these (m) with no way to the sky counts as in a cave, however
## big the room (a cavern's walls are past the enclosure's reach).
const DEEP_FROM := 8.0
const DEEP_TO := 22.0
## Rays to the sky: straight up and SKY_TILTED more this far off vertical.
const SKY_TILT := 0.5
const SKY_TILTED := 4
## A ray gives up after this far (m).
const SKY_REACH := 260.0
## Sphere-tracing steps along a ray (m): the SDF is about metres to rock.
const STEP_MIN := 0.5
const STEP_MAX := 8.0
## Dragons' glow: energy deep in a cave, off below this cave level, fading out
## between these distances (m) from the camera; reach (m) of an adult's light.
const GLOW_ENERGY := 1.6
const GLOW_MIN_LEVEL := 0.05
const GLOW_NEAR := 30.0
const GLOW_FAR := 40.0
const GLOW_RANGE := 16.0


## 0..1 from the depth (m below the land's surface), the enclosure (0 open ..
## 1 closed, `NestSurvey.enclosure_at`) and the share of sky rays that got out.
static func level(depth: float, enclosure: float, sky_open: float) -> float:
	var near := AmbienceRules.cave(depth, enclosure)
	var deep := smoothstep(DEEP_FROM, DEEP_TO, depth) * (1.0 - clampf(sky_open, 0.0, 1.0))
	return maxf(near, deep)


## Directions of the sky rays (unit vectors, up first).
static func sky_directions() -> Array[Vector3]:
	var out: Array[Vector3] = [Vector3.UP]
	for i in SKY_TILTED:
		var a := TAU * i / SKY_TILTED
		out.append(Vector3(sin(SKY_TILT) * cos(a), cos(SKY_TILT), sin(SKY_TILT) * sin(a)))
	return out


## Share of sky rays from `at` that reach open air above the land's surface.
## `sdf(pos) -> float` (negative = rock), `ground(x, z) -> float` (surface height).
static func sky_open(sdf: Callable, ground: Callable, at: Vector3) -> float:
	var dirs := sky_directions()
	var out := 0
	for dir in dirs:
		var t := 0.0
		while t < SKY_REACH:
			var p := at + dir * t
			var d := float(sdf.call(p))
			if d < 0.0:
				break
			if p.y > float(ground.call(p.x, p.z)) + 1.0:
				out += 1
				break
			t += clampf(d * 0.8, STEP_MIN, STEP_MAX)
	return float(out) / dirs.size()


## A dragon's glow (light energy) for the camera's cave level and its
## distance from the camera (m): off outside caves and past GLOW_FAR.
static func glow(cave_level: float, distance: float) -> float:
	if cave_level <= GLOW_MIN_LEVEL:
		return 0.0
	return GLOW_ENERGY * clampf(cave_level, 0.0, 1.0) * (1.0 - smoothstep(GLOW_NEAR, GLOW_FAR, distance))

class_name FogRules
extends RefCounted
## When and where forest fog hangs, and the gap a wing gust blows in it
## (plain, unit-tested; ForestFog draws it). Fog needs three things at once:
## thick woods, night, and rain that has stopped not long ago. All of it
## follows from the seed, the clock and the weather, so every machine sees
## the same fog with nothing sent. See docs/design/forest_fog.md.

## Trees per hectare a biome needs for any fog, and for all of it. (Forest
## 82, redwood 41, swamp 39; snow 13, coast 12, plains 3.)
const TREES_FROM := 18.0
const TREES_FULL := 36.0
## In-game hours after the rain the fog stays at its thickest, and by when
## the ground is dry again (no fog).
const DAMP_FULL_HOURS := 6.0
const DAMP_HOURS := 13.0
## How closely (in-game hours) the past rain is looked through.
const LOOK_STEP := 0.5
## Height of the sun (WorldClock.sun_height) where the evening's fog starts
## to rise, and where it is all there (about 18:30 and 20:15; mirrored at dawn).
const NIGHT_FROM := -0.12
const NIGHT_FULL := -0.55

## The gap of a gust: it reaches this many times the gust's own reach.
const GUST_REACH := 3.2
## Its radius at the far end, as a share of its length.
const GUST_WIDTH := 0.36
## It begins this share of its length behind the chest, so the dragon and
## the camera behind it are in the clear too, and points down only this
## share as much as the gust (else it would go into the ground).
const GUST_BEHIND := 0.22
const GUST_PITCH := 0.3
## Seconds it takes to blow open, stays open, and drifts shut.
const GUST_OPEN := 0.6
const GUST_HOLD := 2.5
const GUST_CLOSE := 6.0


## How wooded a biome is for fog, 0..1, from its trees per hectare.
static func woods(trees_per_hectare: float) -> float:
	return smoothstep(TREES_FROM, TREES_FULL, trees_per_hectare)


## Trees (plants with a trunk to cling to) per hectare in `biome`.
static func trees_per_hectare(biome: BiomeDef, flora: FloraSet) -> float:
	var sum := 0.0
	for id: StringName in biome.flora:
		var def := flora.get_by_id(id)
		if def != null and def.climbable:
			sum += float(biome.flora[id])
	return sum


## 0 by day, 1 deep in the night.
static func night(sun_height: float) -> float:
	return smoothstep(-NIGHT_FROM, -NIGHT_FULL, -sun_height)


## How much of a past rain's damp is left `hours` in-game hours later.
static func damp_left(hours: float) -> float:
	return 1.0 - smoothstep(DAMP_FULL_HOURS, DAMP_HOURS, hours)


## How damp the rain of the last hours left the land at clock `seconds`, 0..1.
static func damp(weather: WeatherState, seconds: float) -> float:
	var most := 0.0
	var h := 0.0
	while h < DAMP_HOURS and most < 0.999:
		var t := seconds - weather.hours(h)
		if t < 0.0:
			break
		most = maxf(most, weather.mix_at(t).rain * damp_left(h))
		h += LOOK_STEP
	return most


## How thick the fog in the woods is, 0..1: damp land at night. None while
## rain still falls (`rain_now` 0..1): it rises as the rain stops.
static func amount(sun_height: float, p_damp: float, rain_now: float) -> float:
	return night(sun_height) * clampf(p_damp, 0.0, 1.0) * (1.0 - clampf(rain_now, 0.0, 1.0))


static func gust_seconds() -> float:
	return GUST_OPEN + GUST_HOLD + GUST_CLOSE


## The gap of a gust from `chest` along `dir` (GustRules.axis) reaching
## `reach` m: [start, direction, length].
static func gust_gap(chest: Vector3, dir: Vector3, reach: float) -> Array:
	var length := reach * GUST_REACH
	var along := Vector3(dir.x, dir.y * GUST_PITCH, dir.z).normalized()
	return [chest - along * length * GUST_BEHIND, along, length * (1.0 + GUST_BEHIND)]


## How clear the gap is `age` seconds after the gust, 0..1.
static func gust_clear(age: float) -> float:
	if age < 0.0 or age >= gust_seconds():
		return 0.0
	return smoothstep(0.0, GUST_OPEN * 0.5, age) * (1.0 - smoothstep(GUST_OPEN + GUST_HOLD, gust_seconds(), age))


## How far along its length the gap has got, 0..1 (fast, then slowing).
static func gust_front(age: float) -> float:
	var left := 1.0 - clampf(age / GUST_OPEN, 0.0, 1.0)
	return 1.0 - left * left

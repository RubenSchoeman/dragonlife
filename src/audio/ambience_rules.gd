class_name AmbienceRules
extends RefCounted
## What the world sounds like where the listener is: how loud the wind, the
## water are, how often wildlife calls, and in a cave how much every sound
## echoes and how much of the world outside is still heard. Plain rules;
## the Ambience node feeds them and plays the result. Levels are 0..1.
## See docs/design/polish.md "Ambience".

## Loop sounds (content/sounds/).
const WIND := &"wind"
const WATER := &"surf"
const RAIN := &"rain"

## The wind is three loops by the air rushing past the ear (owner 2026-12-30:
## the old single loop hissed all the time): a soft breeze, the rush of
## flying fast, and a storm's howl. Calm and low down it is near silent.
const WIND_RUSH := &"wind_rush"
const WIND_HOWL := &"wind_howl"
## Every loop the ambience plays.
## Rain (owner 2026-12-30: too loud, annoying): a soft patter of drops in
## any rain, and a downpour's wash over it only in a storm.
const RAIN_HEAVY := &"rain_heavy"
const LOOPS: Array[StringName] = [WIND, WIND_RUSH, WIND_HOWL, WATER, RAIN, RAIN_HEAVY]
## The patter's level at full rain; it is full from RAIN_FULL rain on.
const RAIN_MAX := 0.6
const RAIN_FULL := 0.6
## The downpour's level in full rain deep in a storm.
const RAIN_HEAVY_MAX := 0.7
## Below the land's surface rain fades from RAIN_DEEP_FROM to RAIN_DEEP_TO m:
## muffled at a cave's mouth, not heard deep in.
const RAIN_DEEP_FROM := 8.0
const RAIN_DEEP_TO := 25.0

## The fair-weather wind (WindField strength 1, times its gust) in m/s.
const BREEZE_MS := 9.0
## Share of the wind felt on the ground; all of it from WIND_OPEN m up.
const WIND_GROUND := 0.6
const WIND_OPEN := 40.0
## The wind is gone this far into a cave (AmbienceRules.cave 0..1).
const CAVE_WIND_GONE := 0.5
## Breeze: from BREEZE_FROM to BREEZE_FULL m/s of air, up to BREEZE_MAX.
const BREEZE_FROM := 1.5
const BREEZE_FULL := 16.0
const BREEZE_MAX := 0.55
## Rush (flying, diving): RUSH_FROM to RUSH_FULL m/s of air.
const RUSH_FROM := 12.0
const RUSH_FULL := 45.0
## Howl: by the wind's own speed (m/s), HOWL_FROM to HOWL_FULL; at least
## HOWL_STORM x the storm's depth wherever a storm is.
const HOWL_FROM := 4.0
const HOWL_FULL := 18.0
const HOWL_STORM := 0.3

## How much of the wind reaches the ear (0..1): less near the ground, none
## a little way into a cave. `height`: above the ground or water (m).
static func exposure(height: float, cave: float) -> float:
	return lerpf(WIND_GROUND, 1.0, smoothstep(0.0, WIND_OPEN, height)) * shelter(cave)


## 1 out in the open, 0 from CAVE_WIND_GONE into a cave on.
static func shelter(cave: float) -> float:
	return 1.0 - smoothstep(0.0, CAVE_WIND_GONE, cave)


## The air speed past the ear (m/s): its velocity against the wind's.
static func air_speed(velocity: Vector3, wind: Vector3) -> float:
	return (velocity - wind).length()


## The breeze loop's level (0..BREEZE_MAX) for `air` m/s past the ear.
static func breeze(air: float, cave: float) -> float:
	return BREEZE_MAX * smoothstep(BREEZE_FROM, BREEZE_FULL, air) * shelter(cave)


static func rush(air: float, cave: float) -> float:
	return smoothstep(RUSH_FROM, RUSH_FULL, air) * shelter(cave)


## The howl's level for the wind's speed at the ear (`wind`, m/s, already
## times its exposure) and how deep in a storm (0..1).
static func howl(wind: float, storm: float, cave: float) -> float:
	return maxf(smoothstep(HOWL_FROM, HOWL_FULL, wind), HOWL_STORM * clampf(storm, 0.0, 1.0)) * shelter(cave)


## Pitches: faster air rushes higher; a stronger gust whistles higher.
static func breeze_pitch(air: float) -> float:
	return lerpf(0.9, 1.15, smoothstep(0.0, BREEZE_FULL, air))


static func rush_pitch(air: float) -> float:
	return lerpf(0.85, 1.35, smoothstep(RUSH_FROM, 50.0, air))


static func howl_pitch(wind: float) -> float:
	return lerpf(0.85, 1.3, smoothstep(HOWL_FROM, 26.0, wind))


## Water is looked for on rings this far out (m), RING_POINTS points each
## (the first ring is the spot itself).
const WATER_RINGS: Array[float] = [0.0, 12.0, 30.0, 60.0]
const RING_POINTS := 8
## Water at least this deep counts (m; a puddle is silent).
const WATER_MIN_DEPTH := 0.5
## Water this far (3D, m) is no longer heard.
const WATER_REACH := 100.0

## Below the surface by this much (m) the enclosure is measured; the cave
## comes in between these enclosures.
const CAVE_DEPTH := 1.5
const CAVE_OPEN := 0.35
const CAVE_CLOSED := 0.75
## The echo (reverb wet level) deep in a cave; none outside.
const ECHO_WET := 0.45
## A source this near the listener (m) is always heard, cave or not (its own
## dragon at the cave's mouth, an animal in the same tunnel).
const OUTSIDE_NEAR := 8.0

## Wildlife falls silent from this height above the ground to the next (m).
const CALLS_HIGH_FROM := 30.0
const CALLS_HIGH_TO := 120.0
## Calls come from this far round the listener (m, flat distance).
const CALL_NEAR := 12.0
const CALL_FAR := 45.0

## How near and how much water there is round `pos`: 1 on it or next to a
## wide sea, falling with distance and height. `water_depth`:
## func(x: float, z: float) -> float (TerrainShape.water_depth_at).
## `sea_level`: height of the water's surface.
static func water_nearness(water_depth: Callable, pos: Vector3, sea_level: float = 0.0) -> float:
	var above := maxf(pos.y - sea_level, 0.0)
	var best := 0.0
	for r in WATER_RINGS:
		var points := 1 if r <= 0.0 else RING_POINTS
		var wet := 0
		for i in points:
			var a := TAU * i / points
			if float(water_depth.call(pos.x + cos(a) * r, pos.z + sin(a) * r)) >= WATER_MIN_DEPTH:
				wet += 1
		if wet == 0:
			continue
		var falloff := clampf(1.0 - sqrt(r * r + above * above) / WATER_REACH, 0.0, 1.0)
		best = maxf(best, sqrt(float(wet) / points) * pow(falloff, 1.5))
	return best


static func water(nearness: float, cave: float) -> float:
	return clampf(nearness, 0.0, 1.0) * (1.0 - cave)


## The patter's loudness from how hard it falls where the listener is (0..1;
## WeatherLayer.rain_level, already none above the deck) and the cave:
## muffled, not silent, just inside; gone deep below (`depth`, m).
static func rain(level: float, cave: float, depth: float = 0.0) -> float:
	return RAIN_MAX * smoothstep(0.0, RAIN_FULL, clampf(level, 0.0, 1.0)) * (1.0 - 0.85 * clampf(cave, 0.0, 1.0)) * rain_reach(depth)


## The downpour's loudness: the rain times how deep in a storm (0..1).
static func rain_heavy(level: float, storm: float, cave: float, depth: float = 0.0) -> float:
	return RAIN_HEAVY_MAX * clampf(level, 0.0, 1.0) * smoothstep(0.2, 0.8, storm) * (1.0 - 0.9 * clampf(cave, 0.0, 1.0)) * rain_reach(depth)


## How much rain still reaches `depth` m below the land's surface.
static func rain_reach(depth: float) -> float:
	return 1.0 - smoothstep(RAIN_DEEP_FROM, RAIN_DEEP_TO, depth)


## Rain heard from a cave is duller (lower).
static func rain_pitch(cave: float) -> float:
	return 1.0 - 0.3 * clampf(cave, 0.0, 1.0)


## How far in a cave the listener is, from its depth below the land's
## surface (m) and the enclosure round it (0 open .. 1 closed).
static func cave(depth: float, enclosure: float) -> float:
	if depth < CAVE_DEPTH:
		return 0.0
	return smoothstep(CAVE_OPEN, CAVE_CLOSED, enclosure)


## Calls a second: {"day": .., "night": ..} for a biome
## (null: none), the daylight (0 night .. 1 day), the cave (0..1) and the
## height above the ground (m).
static func call_rates(biome: BiomeDef, daylight: float, in_cave: float, height: float) -> Dictionary:
	var quiet := (1.0 - in_cave) * (1.0 - smoothstep(CALLS_HIGH_FROM, CALLS_HIGH_TO, height))
	var day := 0.0
	var night := 0.0
	if biome != null:
		if not biome.day_calls.is_empty():
			day = biome.day_call_rate / 60.0 * daylight * quiet
		if not biome.night_calls.is_empty():
			night = biome.night_call_rate / 60.0 * (1.0 - daylight) * quiet
	return {"day": day, "night": night}


## The echo's wet level (0..ECHO_WET) for how far in a cave the listener is.
static func echo(in_cave: float) -> float:
	return ECHO_WET * clampf(in_cave, 0.0, 1.0)


## Whether a sound's source is out in the open: less than CAVE_DEPTH below
## the land's surface over it (`depth`, m; negative is above it).
static func is_outside(depth: float) -> bool:
	return depth < CAVE_DEPTH


## How much of a source is heard (0..1) by a listener `in_cave` (0..1):
## the world outside fades as the listener goes in and is silent deep in;
## sources in the cave too, or within OUTSIDE_NEAR, are heard in full.
static func outside_gain(in_cave: float, source_depth: float, distance: float) -> float:
	if not is_outside(source_depth) or distance <= OUTSIDE_NEAR:
		return 1.0
	return 1.0 - clampf(in_cave, 0.0, 1.0)


## Seconds to the next call at `rate` a second (random arrivals); INF when
## the rate is 0. `roll`: 0..1.
static func next_wait(rate: float, roll: float) -> float:
	if rate <= 0.0:
		return INF
	return -log(1.0 - clampf(roll, 0.0, 0.999999)) / rate


## A sound from `calls` (id -> weight) picked by `roll` (0..1); &"" when
## there are none.
static func pick(calls: Dictionary, roll: float) -> StringName:
	var total := 0.0
	for id: Variant in calls:
		total += maxf(float(calls[id]), 0.0)
	if total <= 0.0:
		return &""
	var at := clampf(roll, 0.0, 0.999999) * total
	var last: StringName = &""
	for id: Variant in calls:
		var w := maxf(float(calls[id]), 0.0)
		if w <= 0.0:
			continue
		last = StringName(str(id))
		if at < w:
			return last
		at -= w
	return last


## Where round the listener a call comes from (flat offset from it), by
## two rolls 0..1: a direction and a distance CALL_NEAR..CALL_FAR.
static func call_offset(roll_angle: float, roll_distance: float) -> Vector3:
	var a := roll_angle * TAU
	var d := lerpf(CALL_NEAR, CALL_FAR, roll_distance)
	return Vector3(cos(a) * d, 0.0, sin(a) * d)


## dB for a level 0..1 on top of a sound's own loudness (silent at 0).
static func level_db(level: float, volume_db: float) -> float:
	if level <= 0.001:
		return -80.0
	return volume_db + linear_to_db(level)

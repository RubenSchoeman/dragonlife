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

## Wind: a breath of it everywhere, more higher up, most at speed.
const WIND_CALM := 0.15
const WIND_HEIGHT := 0.35
const WIND_HIGH := 150.0
const WIND_SPEED := 0.6
const WIND_FAST := 40.0
## Wind pitch from still to WIND_FAST (gusts rush higher).
const WIND_PITCH_MIN := 0.8
const WIND_PITCH_MAX := 1.4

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

## Wind loop level deep in a storm.
const STORM_WIND := 0.85

## Wind level by the listener's speed (m/s), height above the ground or
## water (m) and how far in a cave it is (0..1).
## `storm`: how deep in a storm (WeatherLayer.storm_level): its wind howls.
static func wind(speed: float, height: float, cave: float, storm: float = 0.0) -> float:
	var level := WIND_CALM + WIND_HEIGHT * smoothstep(0.0, WIND_HIGH, height) \
			+ WIND_SPEED * smoothstep(3.0, WIND_FAST, speed)
	level = maxf(level, STORM_WIND * storm)
	return clampf(level, 0.0, 1.0) * (1.0 - cave)


static func wind_pitch(speed: float) -> float:
	return lerpf(WIND_PITCH_MIN, WIND_PITCH_MAX, smoothstep(0.0, WIND_FAST, speed))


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


## Rain's loudness from how hard it falls where the listener is (0..1;
## WeatherLayer.rain_level, already none above the deck) and the cave:
## muffled, not silent, just inside.
static func rain(level: float, cave: float) -> float:
	return clampf(level, 0.0, 1.0) * (1.0 - 0.85 * cave)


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

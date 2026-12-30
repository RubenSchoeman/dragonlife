class_name FogState
extends RefCounted
## The fog in the woods as the game knows it, on every machine (plain): how
## thick it is and, on the server, who is hidden in it. ForestFog draws it.
## See docs/design/forest_fog.md.

## Seconds the weather's damp and a body's hiding are kept before a new look.
const LOOK_EVERY := 0.25

var weather: WeatherState
var storm: StormState
var clock: WorldClock
var shape: TerrainShape
var biomes: BiomeSet
## Biome id -> how wooded it is for fog, 0..1 (FogRules.woods).
var woods := {}
## Set from the console: the thickness (< 0: from the weather), and fog on
## open land too.
var forced := -1.0
var everywhere := false

## Seconds this has run (game time, whatever the clock's rate).
var _time := 0.0
var _damp := 0.0
var _damp_at := -INF
## Gaps blown by gusts: [start, direction, length, time blown] (server).
var _gaps: Array[Array] = []
## Body id -> [time looked, metres it is seen from].
var _seen := {}


func _init(p_shape: TerrainShape, p_biomes: BiomeSet, flora: FloraSet, p_weather: WeatherState, p_storm: StormState, p_clock: WorldClock) -> void:
	shape = p_shape
	biomes = p_biomes
	weather = p_weather
	storm = p_storm
	clock = p_clock
	for biome in biomes.all():
		woods[biome.id] = FogRules.woods(FogRules.trees_per_hectare(biome, flora))


func advance(delta: float) -> void:
	_time += delta
	while not _gaps.is_empty() and _time - float(_gaps[0][3]) >= FogRules.gust_seconds():
		_gaps.pop_front()


func set_forced(level: float, p_everywhere: bool) -> void:
	forced = level
	everywhere = p_everywhere
	_seen.clear()


## How thick the fog in the woods round (x, z) is now, 0..1.
func level_at(at: Vector2) -> float:
	if forced >= 0.0:
		return forced
	var sun := clock.sun_height()
	if FogRules.night(sun) <= 0.0:
		return 0.0
	var now := clock.seconds
	if _time - _damp_at >= LOOK_EVERY:
		_damp_at = _time
		_damp = FogRules.damp(weather, now)
	var damp := maxf(_damp, FogRules.storm_damp(storm, at, now, weather.hours(1.0)))
	return FogRules.amount(sun, damp, maxf(weather.mix_at(now).rain, storm.rain_at(at, now)))


## A wing gust (server): what stands in its gap is not hidden.
func gust(chest: Vector3, dir: Vector3, reach: float) -> void:
	var gap := FogRules.gust_gap(chest, dir, reach)
	gap.append(_time)
	_gaps.append(gap)
	_seen.clear()


## How thick the fog round a body standing at `feet` is, 0..1.
func thickness_at(feet: Vector3) -> float:
	var level := level_at(Vector2(feet.x, feet.z))
	if level <= 0.0:
		return 0.0
	var s := shape.sample(feet.x, feet.z)
	var over := feet.y - maxf(s[0], TerrainShape.SEA_LEVEL)
	if over > FogRules.HIDE_HEIGHT or over < -FogRules.HIDE_HEIGHT:
		return 0.0  # over the fog, or in a cave under it
	if not everywhere:
		var biome := biomes.classify(s[0], s[1], s[2], s[3])
		level *= float(woods.get(biome.id, 0.0)) if biome != null else 0.0
	for g in _gaps:
		level *= 1.0 - FogRules.gap_clear(feet + Vector3.UP, g, _time - float(g[3]))
	return level


## From how far (m) body `id` standing at `feet` can be seen (INF: not hidden).
func seen_from(id: int, feet: Vector3) -> float:
	var kept: Array = _seen.get(id, [])
	if not kept.is_empty() and _time - float(kept[0]) < LOOK_EVERY:
		return kept[1]
	var metres := FogRules.seen_from(thickness_at(feet))
	_seen[id] = [_time, metres]
	return metres


func describe(feet: Vector3) -> String:
	var metres := FogRules.seen_from(thickness_at(feet))
	return "Fog %.2f in the woods here (%s), night %.2f; %s" % [level_at(Vector2(feet.x, feet.z)),
			"set from the console" if forced >= 0.0 else "on its own", FogRules.night(clock.sun_height()),
			"nothing hides you" if metres == INF else "animals and wild dragons see you from %.0f m" % metres]

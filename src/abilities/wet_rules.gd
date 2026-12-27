class_name WetRules
extends RefCounted
## When a player's body gets wet (plain): swimming, standing in a patch that
## douses, under rain, hit by an ability that waters. Wet puts burning out
## and halves new burns (StatusEffects.soak / ignite). The server checks the
## sources every CHECK_TICKS ticks and keeps the body wet for WET_SECONDS
## after the last. See docs/design/rpg_hud.md, "What frozen and wet mean".

## Seconds a body stays wet after it was last made wet.
const WET_SECONDS := 30.0
## Rain (0..1, WeatherLayer's scale) at or above this wets a body.
const RAIN_WETS := 0.3
## Physics ticks between two looks at a player's sources.
const CHECK_TICKS := 10


## What wets or dries a body now: 1 wet, -1 dry at once (a burning patch,
## lava), 0 neither.
static func source(swimming: bool, in_douse: bool, in_burning: bool, rain_level: float) -> int:
	if in_burning:
		return -1
	if swimming or in_douse or rain_level >= RAIN_WETS:
		return 1
	return 0


## An ability hit wets the body when it waters plants (water jet, steam, mud).
static func ability_wets(ab: AbilityDef) -> bool:
	return ab != null and ab.plant_effect == &"water"


## How hard it rains on a point (0..1), as WeatherLayer's rain: the
## weather's rain (thinning in and over the cloud deck) or a storm's,
## whichever is more; none under `ground_above` (m of terrain over it) of 4 m.
static func rain(weather_rain: float, overcast: float, storm_k: float, storm_rain: float, y: float, ground_above: float) -> float:
	var below := 1.0 - smoothstep(WeatherLayer.DECK_BASE, WeatherLayer.DECK_BASE + WeatherLayer.DECK_THICKNESS * 0.5 + WeatherLayer.DECK_LUMP, y) * overcast
	var storm := storm_k * (1.0 - smoothstep(WeatherLayer.STORM_TOP.x, WeatherLayer.STORM_TOP.y, y)) * storm_rain
	var covered := smoothstep(1.0, 4.0, ground_above)
	return maxf(weather_rain * below, storm) * (1.0 - covered)


## `rain` at world point `p` in `world` now.
static func rain_at(world: World, p: Vector3) -> float:
	if world == null or world.weather == null:
		return 0.0
	var t := world.clock.seconds
	var mix := world.weather.mix_at(t)
	var k := 0.0
	var storm_rain := 0.0
	if world.storm != null and world.storm.def != null and world.storm.is_on(t):
		k = world.storm.strength_at(Vector2(p.x, p.z), t)
		storm_rain = world.storm.def.rain
	var above := world.shape.height_at(p.x, p.z) - p.y if world.shape != null else 0.0
	return rain(mix.rain, mix.overcast, k, storm_rain, p.y, above)

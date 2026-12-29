class_name SkyRig
extends Node3D
## Sky, sun/moon light, ambient light and fog, driven by a WorldClock.
## Client only. One shadow-casting light serves as the sun by day and as the
## moon by night. The sky itself is sky.gdshader: the gradient, a big sun, a
## big moon with phases and stars (owner request 2026-12-27).

const DAY_TOP := Color(0.22, 0.42, 0.85)
const DAY_HORIZON := Color(0.62, 0.77, 0.93)
const NIGHT_TOP := Color(0.01, 0.015, 0.04)
const NIGHT_HORIZON := Color(0.035, 0.05, 0.1)
const DUSK_HORIZON := Color(0.95, 0.5, 0.25)
const DAY_AMBIENT := Color(0.5, 0.55, 0.62)
const NIGHT_AMBIENT := Color(0.05, 0.065, 0.12)
const SUN_COLOR := Color(1.0, 0.97, 0.9)
const SUN_LOW_COLOR := Color(1.0, 0.6, 0.35)
const MOON_COLOR := Color(0.55, 0.65, 1.0)
const SUN_ENERGY := 1.25
const MOON_ENERGY := 0.12
## The sky colours are only re-sent this often (seconds); the light moves every frame.
const COLOR_UPDATE_INTERVAL := 0.2
const FOG_DENSITY := 0.0005
## Fog density and colour (lit by the daylight) inside a cloud.
const CLOUD_FOG_DENSITY := 0.035
const CLOUD_FOG_COLOR := Color(0.86, 0.88, 0.92)
## Deep in a cave (docs/design/caves.md): short dark fog, little ambient
## light and sun (the terrain shader already keeps the sun off cave walls).
const CAVE_FOG_DENSITY := 0.03
const CAVE_FOG_COLOR := Color(0.006, 0.008, 0.012)
const CAVE_AMBIENT := 0.3
const CAVE_SUN := 0.15
## A fully grey (overcast) sky by day.
const GREY_TOP := Color(0.4, 0.43, 0.48)
const GREY_HORIZON := Color(0.6, 0.62, 0.66)

## The sun's and the moon's angular radius (rad; the real ones are ~0.0047:
## drawn big so they read in a low-poly world).
const SUN_SIZE := 0.065
const MOON_SIZE := 0.055
## The sky colour of the sun disc and glow (HDR-ish: the tonemapper whitens it).
const SUN_DISC := Color(1.0, 0.93, 0.75)
const SUN_DISC_LOW := Color(1.0, 0.55, 0.25)
const MOON_DISC := Color(0.86, 0.89, 1.0)
## Days in a lunar cycle, and how far (rad) the moon swings from opposite the sun.
const MOON_CYCLE_DAYS := 8.0
const MOON_SWING := 1.1
## The sky curve (as ProceduralSkyMaterial's default; cloud.gdshader copies it).
const SKY_CURVE := 0.15
const SKY_SHADER := preload("res://src/world/shaders/sky.gdshader")

## How much brighter the ambient light and the sky get at a full flash.
const FLASH_AMBIENT := 2.5
const FLASH_SKY := 1.2
## Share of the sky's colour and of the ambient light left deep in a storm.
const STORM_SKY := 0.5
const STORM_AMBIENT := 0.5

var clock: WorldClock
var light: DirectionalLight3D
var environment: Environment

## How deep the camera is inside a cloud, 0..1 (set by CloudLayer): thickens
## the fog to a white-out.
var in_cloud := 0.0
## The same for the overcast deck (set by WeatherLayer).
var in_deck := 0.0
## The weather where the camera is (WeatherLayer): multipliers on the sun's
## light and the fog, and how grey the sky is (0..1).
var weather_sun := 1.0
var weather_fog := 1.0
var weather_grey := 0.0
## A lightning flash (0..1, LightningView sets it and lets it fall): the
## sky and the ambient light brighten for a moment.
var flash := 0.0
## How deep in a storm the camera is (0..1, WeatherLayer): the sky and the
## ambient light darken.
var storm_dark := 0.0
## How far in a cave the camera is (0..1, CaveSense).
var in_cave := 0.0
## The local dragon's night vision (NightVision sets them): its strength
## now (0..1, NightVisionRules.strength), sight and reach (m).
var night_vision := 0.0
var night_sight := 1.0
var night_range := 30.0

var _sky_material: ShaderMaterial
var _top := DAY_TOP
var _horizon := DAY_HORIZON
var _to_sun := Vector3.UP
var _since_colors := INF
## The ambient colour before night vision (set with the sky colours).
var _ambient_base := NIGHT_AMBIENT


func _init(p_clock: WorldClock, shadows: bool = true) -> void:
	clock = p_clock
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = SKY_SHADER
	_sky_material.set_shader_parameter(&"sky_curve", SKY_CURVE)
	_sky_material.set_shader_parameter(&"sun_size", SUN_SIZE)
	_sky_material.set_shader_parameter(&"moon_size", MOON_SIZE)
	_sky_material.set_shader_parameter(&"moon_color", MOON_DISC)
	var sky := Sky.new()
	sky.sky_material = _sky_material

	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	# Flat ambient colour: cheaper than sky-based ambient, which would have to
	# be re-rendered whenever the sky changes.
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_density = FOG_DENSITY
	environment.fog_sky_affect = 0.0
	var world_env := WorldEnvironment.new()
	world_env.environment = environment
	add_child(world_env)

	light = DirectionalLight3D.new()
	light.shadow_enabled = shadows
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	light.directional_shadow_max_distance = 350.0
	add_child(light)


func _process(delta: float) -> void:
	var t := Time.get_ticks_usec()
	_do_process(delta)
	PerfStats.since(&"sky", t)


func _do_process(delta: float) -> void:
	var sun_height := clock.sun_height()
	var angle := (clock.hour() - 6.0) / 24.0 * TAU
	# Tilted so the sun never passes straight overhead.
	var to_sun := Vector3(cos(angle), sin(angle), 0.35).normalized()
	_to_sun = to_sun
	var is_moon := sun_height < -0.03
	light.look_at_from_position(Vector3.ZERO, to_sun if is_moon else -to_sun)
	_sky_material.set_shader_parameter(&"sun_dir", to_sun)
	_sky_material.set_shader_parameter(&"moon_dir", moon_dir())
	var cloud_fog := smoothstep(0.0, 0.25, maxf(in_cloud, in_deck))
	environment.fog_density = lerpf(FOG_DENSITY * weather_fog, CLOUD_FOG_DENSITY, cloud_fog)
	# Inside a cloud under a grey sky (a storm) the white-out is grey.
	environment.fog_light_color = _horizon.lerp(CLOUD_FOG_COLOR * lerpf(0.08, 1.0, clock.daylight()) * (1.0 - 0.55 * weather_grey), cloud_fog)
	# A cave's own dark fog over everything else.
	environment.fog_density = lerpf(environment.fog_density, CAVE_FOG_DENSITY, in_cave)
	environment.fog_light_color = environment.fog_light_color.lerp(CAVE_FOG_COLOR, in_cave)
	environment.ambient_light_energy = (1.0 + flash * FLASH_AMBIENT) * lerpf(1.0, CAVE_AMBIENT, in_cave)
	environment.background_energy_multiplier = 1.0 + flash * FLASH_SKY
	_apply_night_vision()

	_since_colors += delta
	if _since_colors < COLOR_UPDATE_INTERVAL:
		return
	_since_colors = 0.0
	var day := clock.daylight()
	var dusk := clampf(1.0 - absf(sun_height) / 0.3, 0.0, 1.0)
	var horizon := NIGHT_HORIZON.lerp(DAY_HORIZON, day).lerp(DUSK_HORIZON, dusk * 0.6)
	var top := NIGHT_TOP.lerp(DAY_TOP, day)
	horizon = horizon.lerp(NIGHT_HORIZON.lerp(GREY_HORIZON, day), weather_grey)
	top = top.lerp(NIGHT_TOP.lerp(GREY_TOP, day), weather_grey)
	horizon = horizon.lerp(horizon * STORM_SKY, storm_dark)
	top = top.lerp(top * STORM_SKY, storm_dark)
	_sky_material.set_shader_parameter(&"top_color", top)
	_sky_material.set_shader_parameter(&"horizon_color", horizon)
	_sky_material.set_shader_parameter(&"ground_horizon_color", horizon)
	_sky_material.set_shader_parameter(&"ground_bottom_color", horizon.darkened(0.3))
	_horizon = horizon
	_top = top
	# Clouds and storms hide the sun, the moon and the stars.
	var clear := (1.0 - weather_grey) * (1.0 - storm_dark) * (1.0 - smoothstep(0.0, 0.25, maxf(in_cloud, in_deck)))
	_sky_material.set_shader_parameter(&"sun_vis", smoothstep(-0.12, 0.02, sun_height) * clear)
	_sky_material.set_shader_parameter(&"sun_color", SUN_DISC_LOW.lerp(SUN_DISC, smoothstep(0.0, 0.4, sun_height)))
	_sky_material.set_shader_parameter(&"moon_vis", lerpf(1.0, 0.35, day) * clear)
	_sky_material.set_shader_parameter(&"stars", (1.0 - smoothstep(0.0, 0.5, day)) * clear)
	# Under a grey sky the light comes from all of it: brighter ambient,
	# soft sun shadows.
	_ambient_base = NIGHT_AMBIENT.lerp(DAY_AMBIENT, day) * (1.0 + 0.25 * weather_grey) * lerpf(1.0, STORM_AMBIENT, storm_dark)
	environment.ambient_light_color = NightVisionRules.ambient_color(_ambient_base, night_vision)
	light.shadow_opacity = 1.0 - 0.75 * weather_grey
	if is_moon:
		light.light_color = MOON_COLOR
		light.light_energy = MOON_ENERGY * smoothstep(0.03, 0.2, -sun_height) * weather_sun * lerpf(1.0, CAVE_SUN, in_cave)
	else:
		light.light_color = SUN_LOW_COLOR.lerp(SUN_COLOR, smoothstep(0.0, 0.35, sun_height))
		light.light_energy = SUN_ENERGY * smoothstep(-0.03, 0.15, sun_height) * weather_sun * lerpf(1.0, CAVE_SUN, in_cave)


## Night vision over the light and fog just set (NightVisionRules).
func _apply_night_vision() -> void:
	var s := night_vision
	environment.ambient_light_energy = NightVisionRules.ambient_energy(environment.ambient_light_energy, s, night_sight)
	environment.ambient_light_color = NightVisionRules.ambient_color(_ambient_base, s)
	environment.fog_density = NightVisionRules.fog_density(environment.fog_density, s, night_range)
	environment.adjustment_enabled = s > 0.001
	environment.adjustment_saturation = NightVisionRules.saturation(s)


## Unit vector towards the sun (below the horizon at night).
func to_sun() -> Vector3:
	return _to_sun


## The sky's horizon colour now (the world's fog colour outside clouds).
func horizon_color() -> Color:
	return _horizon


## The sky's colour straight up now.
func top_color() -> Color:
	return _top


## The sky material's horizon-to-top curve (cloud.gdshader copies the gradient).
func sky_curve() -> float:
	return SKY_CURVE


## Unit vector towards the moon: opposite the sun, swinging ahead of and
## behind it over a MOON_CYCLE_DAYS cycle, so its lit part (phase) changes
## from night to night.
func moon_dir() -> Vector3:
	return SkyRig.moon_dir_at(clock.hour(), float(clock.day()))


## The moon direction at `hour` of day `day` (plain; unit-tested).
static func moon_dir_at(hour: float, day: float) -> Vector3:
	var swing := MOON_SWING * sin((day + hour / 24.0) / MOON_CYCLE_DAYS * TAU)
	var angle := (hour - 6.0) / 24.0 * TAU + PI + swing
	return Vector3(cos(angle), sin(angle), -0.35).normalized()

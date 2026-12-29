class_name NightVisionRules
extends RefCounted
## Night vision (owner request 2026-12-29): a dragon's eyes light up the
## dark for its own player only, at night and in caves. Toggled with G; the
## Night eyes upgrade raises `night_sight` (how bright) and `night_range`
## (how far). Plain rules; NightVision applies them to the picture
## (SkyRig's ambient light, fog and saturation, a light round the head).
## See docs/design/night_vision.md.

## Seconds the eyes take to adjust, on and off.
const FADE := 0.6
## Ambient light energy at full night vision for sight 1 (the sky rig's
## ambient energy is raised to at least this), and its tint.
const AMBIENT := 0.9
const TINT := Color(0.42, 0.55, 0.48)
## Colour saturation left at full night vision (eyes see little colour in
## the dark).
const SATURATION := 0.45
## Energy of the light round the head at sight 1.
const LIGHT := 1.6
## The fog at full night vision is no thicker than this over the range
## (density = FOG_REACH / range): beyond the range it fades out.
const FOG_REACH := 1.2
## Below this darkness night vision does nothing (a bright day).
const MIN_DARK := 0.05


## Why night vision cannot be turned on ("" = it can).
static func refusal(is_egg: bool, dead: bool) -> String:
	if dead:
		return "You are dead"
	if is_egg:
		return "An egg cannot see yet"
	return ""


## How dark the view is (0 bright day .. 1 deep night or deep in a cave),
## from the clock's `daylight` (0..1) and how far in a cave the camera is.
static func darkness(daylight: float, in_cave: float) -> float:
	return clampf(maxf(1.0 - daylight, in_cave), 0.0, 1.0)


## The eyes' adjustment (0..1) after `delta` s, turned `on` or off.
static func glide(level: float, on: bool, delta: float) -> float:
	return move_toward(level, 1.0 if on else 0.0, delta / FADE)


## How strongly night vision shows now (0..1): the eyes' adjustment times
## how dark it is; nothing on a bright day.
static func strength(level: float, dark: float) -> float:
	if dark < MIN_DARK:
		return 0.0
	return clampf(level, 0.0, 1.0) * smoothstep(MIN_DARK, 0.5, dark)


## The ambient light's energy at strength `s` with `sight`, from `base`
## (never darker than without it).
static func ambient_energy(base: float, s: float, sight: float) -> float:
	return lerpf(base, maxf(base, AMBIENT * sight), s)


## The ambient light's colour at strength `s`, from `base`.
static func ambient_color(base: Color, s: float) -> Color:
	return base.lerp(TINT, s)


## The fog's density at strength `s` for `reach` (m), from `base`: thinned
## to the reach (never thicker than without it).
static func fog_density(base: float, s: float, reach: float) -> float:
	return lerpf(base, minf(base, FOG_REACH / maxf(reach, 1.0)), s)


## The picture's colour saturation at strength `s`.
static func saturation(s: float) -> float:
	return lerpf(1.0, SATURATION, s)


## Energy of the light round the head at strength `s` with `sight`.
static func light_energy(s: float, sight: float) -> float:
	return LIGHT * sight * s

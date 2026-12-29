class_name NightVisionRules
extends RefCounted
## Night vision (owner request 2026-12-29): a dragon's eyes light up the
## dark for its own player only, at night and in caves. G turns it on and
## off; it is a charge like the hunt sense: it runs down while on and fills
## again while off (owner play-test 2026-12-29), and the Night eyes upgrade
## lengthens it (`night_seconds`). Also how brightly dragons' eyes glow in
## the dark. Plain rules; NightVision applies them to the picture
## (SkyRig's ambient light, fog and saturation; the `night_vision` shader
## global that gives cave rock its ambient light back).
## See docs/design/night_vision.md.

## Seconds the eyes take to adjust, on and off.
const FADE := 0.6
## Share of a full charge that must be back before it may start.
const MIN_START := 0.25
## How brightly dragons' eyes glow at full dark (emission energy).
const EYE_GLOW := 3.0
## Ambient light energy at full night vision (the sky rig's
## ambient energy is raised to at least this), and its colour: neutral
## grey (owner play-test 2026-12-29: not green).
const AMBIENT := 1.4
const TINT := Color(0.5, 0.5, 0.5)
## Colour saturation left at full night vision (a little less colour).
const SATURATION := 0.8
## The fog at full night vision is no thicker than this
## (density = FOG_REACH / reach): about half faded at the reach, so the
## reach is how far the dragon sees (exponential fog).
const FOG_REACH := 0.7
## Below this darkness night vision does nothing (a bright day).
const MIN_DARK := 0.05


## Why night vision cannot be turned on ("" = it can): `have` seconds of
## charge of `full`, filling at `rate` (s of charge a second).
static func refusal(is_egg: bool, dead: bool, have: float, full: float, rate: float) -> String:
	if dead:
		return "You are dead"
	if is_egg:
		return "An egg cannot see yet"
	var need := full * MIN_START
	if have < need - 0.001:
		return "Your eyes need rest (%d s)" % ceili((need - have) / maxf(rate, 0.001))
	return ""


## How fast a used charge fills (s of charge a second): a full charge in
## `cooldown` s.
static func refill_rate(full: float, cooldown: float) -> float:
	return full / maxf(cooldown, 0.1)


## The charge (s) after `delta` s: running down while `on`, filling at
## `rate` while off, within 0..`full`.
static func charge_after(charge: float, on: bool, delta: float, full: float, rate: float) -> float:
	if on:
		return maxf(charge - delta, 0.0)
	return minf(charge + delta * rate, full)


## How brightly a dragon's eyes glow (0..1) at `dark` (0 day .. 1 night
## or deep in a cave).
static func eye_glow(dark: float) -> float:
	return smoothstep(0.2, 0.8, dark)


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


## The ambient light's energy at strength `s`, from `base` (never darker
## than without it).
static func ambient_energy(base: float, s: float) -> float:
	return lerpf(base, maxf(base, AMBIENT), s)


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


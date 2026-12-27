class_name ImpactRules
extends RefCounted
## How hard a melee blow lands on screen: the attacker's lunge, hit-stop,
## camera shake and the target's flinch, from the health it took. Plain
## rules. See docs/design/attack_anims.md.

## Health lost at which the effects are at their strongest.
const FULL := 30.0
## Attacker's extra lunge (m, × its size) and how long it takes to ease out.
const LUNGE := Vector2(0.25, 0.5)
const LUNGE_SECONDS := 0.2
## Hit-stop (s), and how fast the stopped animators run meanwhile.
const STOP := Vector2(0.05, 0.11)
const STOP_RATE := 0.05
## Camera trauma when this machine's body was struck, and when it struck.
const SHAKE_STRUCK := Vector2(0.25, 0.6)
const SHAKE_STRIKING := Vector2(0.15, 0.35)
## Metres of shake at trauma 1, and trauma lost per second.
const SHAKE_METRES := 0.6
const SHAKE_DECAY := 2.5
## Flinch: how far the body is shoved (m, × its size), how far it turns
## away (rad), and how long it takes to ease out (s).
const FLINCH_SHOVE := 0.25
const FLINCH_TURN := 0.25
const FLINCH_SECONDS := 0.35


## 0..1: how strong a blow that took `lost` health is (a scratch still shows).
static func strength(lost: float) -> float:
	return clampf(lost / FULL, 0.0, 1.0)


static func lunge(lost: float) -> float:
	return lerpf(LUNGE.x, LUNGE.y, strength(lost))


static func stop(lost: float) -> float:
	return lerpf(STOP.x, STOP.y, strength(lost))


static func shake(lost: float, struck: bool) -> float:
	var range := SHAKE_STRUCK if struck else SHAKE_STRIKING
	return lerpf(range.x, range.y, strength(lost))


## Flinch amount 0.4..1 (a light blow still jolts).
static func flinch(lost: float) -> float:
	return lerpf(0.4, 1.0, strength(lost))


## Seconds to wait before showing an impact that took `travelled` seconds to
## arrive, so it lands on the strike's contact (`contact`, s after the press).
static func delay(contact: float, travelled: float) -> float:
	return maxf(contact - travelled, 0.0)


## Camera offset (m) for `trauma` at time `t` (s): trauma² so small knocks
## stay small; a noise of a few sines.
static func shake_offset(trauma: float, t: float) -> Vector3:
	if trauma <= 0.0:
		return Vector3.ZERO
	var amp := trauma * trauma * SHAKE_METRES
	return Vector3(sin(t * 41.0) + 0.5 * sin(t * 73.0 + 1.3),
			sin(t * 47.0 + 0.7) + 0.5 * sin(t * 89.0),
			0.5 * sin(t * 37.0 + 2.1)) * amp / 1.5


## A decaying jolt: 0..1 `age` seconds after a blow lasting `seconds`; peaks
## quickly (the first fifth), then eases out.
static func jolt(age: float, seconds: float) -> float:
	if age < 0.0 or age >= seconds:
		return 0.0
	var u := age / seconds
	if u < 0.15:
		return u / 0.15
	var r := (u - 0.15) / 0.85
	return (1.0 - r) * (1.0 - r)

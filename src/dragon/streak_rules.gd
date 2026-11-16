class_name StreakRules
extends RefCounted
## How strongly the wing tips trail streaks (WingStreaks): flying fast or
## turning tight. Plain rules. The static vars are the tuning knobs; the
## console command `streaks` changes them while playing.

## Every streak's strength times this (0 = no streaks).
static var strength := 1.0
## Speed along the path, as a share of the glide speed: streaks start at
## `speed_from` and are full at `speed_full`.
static var speed_from := 1.8
static var speed_full := 3.0
## Turn load (sideways pull in g: turn rate × speed / gravity): streaks start
## at `turn_from` and are full at `turn_full`. A full bank at glide speed
## pulls about 1.5 (the turn rate is capped: faster, it pulls more).
static var turn_from := 1.0
static var turn_full := 1.5
## Seconds a streak lasts behind the wing tip.
static var length := 0.45


## 0..1: how strongly a dragon in `mode` trails streaks, flying `h` m/s
## forward and `vy` m/s up while turning at `turn_rate` rad/s.
static func amount(d: DragonDef, mode: int, dead: bool, h: float, vy: float, turn_rate: float) -> float:
	if mode != DragonMode.AIR or dead or strength <= 0.0:
		return 0.0
	var s := Vector2(h, vy).length()
	var glide := maxf(d.glide_speed, 0.1)
	var fast := _ramp(s / glide, speed_from, speed_full)
	var load := absf(turn_rate) * s / maxf(d.gravity, 0.1)
	# A tight turn only streaks at a real flying speed (not hovering).
	var tight := _ramp(load, turn_from, turn_full) * clampf(s / glide, 0.0, 1.0)
	return clampf(maxf(fast, tight) * strength, 0.0, 1.0)


static func _ramp(x: float, from: float, full: float) -> float:
	if full <= from:
		return 1.0 if x >= from else 0.0
	return smoothstep(from, full, x)

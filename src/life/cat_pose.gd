class_name CatPose
extends RefCounted
## How a big cat moves (CreatureView draws it; owner request 2026-11-26):
## its legs step in a cat's walk and gallop (the timings of DragonGait),
## planted feet sweep back under the body, a swinging leg folds at the knee;
## at a gallop the back flexes and the body rises once a stride; walking the
## body sways a little; the tail hangs and sways slowly when it walks and
## streams out behind at a gallop. A handful of angles a frame (cheap).
## Plain rules (no scene tree). See docs/design/fauna.md, "Big cats".

## Leg order: as the mesh's hips (fore left, fore right, hind left, hind right).
const LEGS: Array[StringName] = [&"fl", &"fr", &"hl", &"hr"]
## Largest swing of a leg from the hip either way (rad).
const MAX_SWING := 0.85
## How far a swinging leg folds at the knee (rad), walking and galloping.
const KNEE_WALK := 0.9
const KNEE_GALLOP := 1.4
## Galloping: the back's flex (rad) and the body's rise (share of hip height).
const FLEX := 0.08
const RISE := 0.06
## Walking: the body's sway (rad).
const SWAY := 0.035
## Below this speed (m/s) the legs ease to standing.
const STILL := 0.3
## Tail: how far it lifts at a gallop (rad), its slow sway (rad, per s).
const TAIL_LIFT := 0.75
const TAIL_SWAY := 0.3
const TAIL_RATE := 1.3

## Hip swing (+ = foot forward) and knee fold (− = paw back) per leg.
var hip: Array[float] = [0.0, 0.0, 0.0, 0.0]
var knee: Array[float] = [0.0, 0.0, 0.0, 0.0]
## Body: pitch (+ = nose up), rise (m), roll (rad).
var pitch := 0.0
var rise := 0.0
var roll := 0.0
## Tail: lift of the base (− = up), its sway (yaw), the tip's curl.
var tail_lift := 0.0
var tail_sway := 0.0
var tail_curl := 0.0


## The pose at `stride` (0..1) for a cat moving at `speed` (m/s), `run`
## (0 walking .. 1 galloping, DragonGait.run_amount), with hips
## `hip_height` m over the ground, `clock` seconds (the tail's sway).
static func at(stride: float, speed: float, run: float, hip_height: float, clock: float) -> CatPose:
	var p := CatPose.new()
	var moving := clampf(speed / STILL, 0.0, 1.0)
	var duty := DragonGait.duty(run)
	# A planted foot sweeps back as far as the body moves over it.
	var stance := DragonGait.stride_length(speed, hip_height, run) * duty
	var swing := minf(asin(clampf(stance / maxf(2.0 * hip_height, 0.01), 0.0, 0.95)), MAX_SWING) * moving
	var fold := lerpf(KNEE_WALK, KNEE_GALLOP, run) * moving
	for i in LEGS.size():
		var ph := DragonGait.leg_phase(stride, LEGS[i], run)
		if ph < duty:
			p.hip[i] = lerpf(swing, -swing, ph / duty)
			p.knee[i] = 0.0
		else:
			var s := (ph - duty) / (1.0 - duty)
			p.hip[i] = lerpf(-swing, swing, smoothstep(0.0, 1.0, s))
			p.knee[i] = -fold * sin(PI * s)
	var wave := sin(TAU * stride)
	p.pitch = FLEX * run * wave * moving
	p.rise = RISE * hip_height * run * maxf(cos(TAU * stride), 0.0) * moving
	p.roll = SWAY * (1.0 - run) * wave * moving
	var sway := sin(clock * TAU * TAIL_RATE * 0.25)
	p.tail_lift = -TAIL_LIFT * run
	p.tail_sway = TAIL_SWAY * (1.0 - 0.7 * run) * sway
	p.tail_curl = lerpf(-0.35 + 0.25 * sin(clock * TAU * TAIL_RATE * 0.25 - 1.0), 0.25, run)
	return p

class_name DragonGait
extends RefCounted
## A dragon's gaits on the ground, like a cat's: a prowl when walking (one
## foot at a time, each hind foot followed by the fore foot on its side) and
## a gentle rotary gallop when running (both hind feet, then both fore feet,
## a little apart). Plain rules shared by DragonAnimator and the footstep
## sounds. See docs/design/dragon.md "Animation".
##
## A stride is one full cycle of all four legs; its phase runs 0..1 here
## (the animator keeps it in radians). A leg's own phase is the stride
## phase minus its offset, wrapped: its foot comes down at 0, is on the
## ground until `duty`, and swings forward for the rest.

const LEGS: Array[StringName] = [&"fl", &"fr", &"hl", &"hr"]
## Where in the stride each foot comes down. Walk: hl, fl, hr, fr (a cat's
## lateral walk). Gallop: hl, hr, fr, fl (rotary).
const WALK_OFFSETS := {&"hl": 0.0, &"fl": 0.25, &"hr": 0.5, &"fr": 0.75}
const GALLOP_OFFSETS := {&"hl": 0.0, &"hr": 0.1, &"fr": 0.5, &"fl": 0.6}
## Share of the stride a foot is on the ground.
const WALK_DUTY := 0.58
const GALLOP_DUTY := 0.38
## Stride length in leg lengths. Walking: WALK_STRIDE_BASE +
## WALK_STRIDE_SPEED × √(speed / leg length), short enough that a planted
## foot can stay put under the body (~2 leg lengths at walking speed).
## Galloping: STRIDE_BASE + STRIDE_SPEED × √(speed / leg length) +
## STRIDE_GALLOP (a gallop's bounds are long). Blended by the run amount.
const WALK_STRIDE_BASE := 1.1
const WALK_STRIDE_SPEED := 0.47
const STRIDE_BASE := 1.6
const STRIDE_SPEED := 0.9
const STRIDE_GALLOP := 0.5
## Used when no def is known (the footstep sounds without a drawn model).
const DEFAULT_WALK_SPEED := 5.0
const DEFAULT_RUN_SPEED := 11.0
const DEFAULT_LEG := 1.5


## 0 at walking speed or slower, 1 at running speed, eased between.
static func run_amount(speed: float, walk_speed := DEFAULT_WALK_SPEED, run_speed := DEFAULT_RUN_SPEED) -> float:
	if run_speed <= walk_speed:
		return 1.0 if speed > walk_speed else 0.0
	return smoothstep(walk_speed, run_speed, speed)


## Distance covered in one stride (m). Longer legs take longer strides.
static func stride_length(speed: float, leg_length := DEFAULT_LEG, run := 0.0) -> float:
	var leg := maxf(leg_length, 0.05)
	var k := sqrt(maxf(speed, 0.0) / leg)
	var walk := WALK_STRIDE_BASE + WALK_STRIDE_SPEED * k
	var gallop := STRIDE_BASE + STRIDE_SPEED * k + STRIDE_GALLOP
	return leg * lerpf(walk, gallop, run)


## Strides per second.
static func stride_rate(speed: float, leg_length := DEFAULT_LEG, run := 0.0) -> float:
	return maxf(speed, 0.0) / stride_length(speed, leg_length, run)


static func duty(run: float) -> float:
	return lerpf(WALK_DUTY, GALLOP_DUTY, run)


## Where in the stride (0..1) this leg's foot comes down.
static func offset(leg: StringName, run: float) -> float:
	return lerpf(WALK_OFFSETS[leg], GALLOP_OFFSETS[leg], run)


## The leg's own phase (0..1): 0 = foot down, `duty` = foot up.
static func leg_phase(stride: float, leg: StringName, run: float) -> float:
	return fposmod(stride - offset(leg, run), 1.0)


static func on_ground(stride: float, leg: StringName, run: float) -> bool:
	return leg_phase(stride, leg, run) < duty(run)


## How many feet are on the ground at this point of the stride.
static func feet_down(stride: float, run: float) -> int:
	var n := 0
	for leg: StringName in LEGS:
		if on_ground(stride, leg, run):
			n += 1
	return n


## The legs whose feet came down while the stride moved forward from `from`
## to `to` (0..1, wrapped; less than a whole stride).
static func footfalls(from: float, to: float, run: float) -> Array[StringName]:
	var out: Array[StringName] = []
	if is_equal_approx(from, to):
		return out
	for leg: StringName in LEGS:
		var mark := offset(leg, run)
		var crossed := (from < mark and mark <= to) if to >= from else (mark > from or mark <= to)
		if crossed:
			out.append(leg)
	return out

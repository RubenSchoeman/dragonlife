class_name DragonSoundCues
extends RefCounted
## Which body sounds a dragon makes this frame, from the state every machine
## already has of it (the network flags, mode and speeds): wing beats,
## footfalls, landing, splash, digging, eating, bite, claw, death, display
## call, an egg's knock, a hurt grunt, a held breath. Plain rules; DragonSounds plays them.
## See docs/design/polish.md "Where sounds come from".

const WING := &"wing_beat"
const STEP := &"footstep"
const LAND := &"land"
const SPLASH := &"splash"
const PADDLE := &"paddle"
const DIG := &"dig"
const CHOMP := &"chomp"
const BITE := &"bite_snap"
const CLAW := &"claw_swipe"
const DEATH := &"dragon_death"
const CALL := &"dragon_call"
const HURT := &"dragon_hurt"
const KNOCK := &"egg_knock"
## The dragon's breath (DragonSounds plays its ability's `sound`).
const BREATH := &"breath"
## Every cue this class can give.
const ALL: Array[StringName] = [WING, STEP, LAND, SPLASH, PADDLE, DIG, CHOMP, BITE, CLAW, DEATH, CALL, HURT, KNOCK, BREATH]

const DIG_EVERY := 0.35
const CHOMP_EVERY := 0.45
const KNOCK_EVERY := 0.5
## A breath's roar is a burst this often while held (each overlaps the next).
const BREATH_EVERY := 0.3
## Ground speed (m/s) under which no footfalls are heard.
const STEP_MIN_SPEED := 0.4
## Falling faster than this (m/s) when touching down gives a thud.
const LAND_MIN_FALL := 3.0
## How fast the remembered fall speed fades (m/s per second).
const FALL_FADE := 40.0
## Health lost at once (points) before a grunt, and seconds between grunts.
const HURT_MIN := 0.5
const HURT_EVERY := 0.4

## Its state, written before each update (as DragonAnimator's).
var mode: int = DragonMode.GROUND
var speed := 0.0
var vertical_speed := 0.0
var flapping := false
var digging := false
var eating := false
var biting := false
var clawing := false
var tailing := false
var gusting := false
var dead := false
var displaying := false
var egg := false
var wobbling := false
var breathing := false
## Its health, when this machine knows it (the player's own dragon); -1 =
## unknown (no hurt grunts).
var health := -1.0
## Wing-beat and stride phases (radians) taken from the drawn animation
## when `external_phases`; otherwise kept here with the animation's rates.
var external_phases := false
var flap_phase := 0.0
var walk_phase := 0.0
## 0 walking .. 1 galloping (DragonGait): which feet land when.
var run := 0.0

var _first := true
var _last_flap := 0.0
var _last_walk := 0.0
var _last_mode: int = DragonMode.GROUND
var _fall_speed := 0.0
var _was := {}
var _dig_clock := 0.0
var _chomp_clock := 0.0
var _knock_clock := 0.0
var _breath_clock := 0.0
var _last_health := -1.0
var _hurt_rest := 0.0


## The cues due this frame: an Array of [cue id, loudness 0..1].
func update(delta: float) -> Array:
	var out := []
	if not external_phases:
		_advance_phases(delta)
	var in_air := mode == DragonMode.AIR
	var on_ground := mode == DragonMode.GROUND
	var alive := not dead
	if _first:
		_first = false
		_remember(in_air, delta)
		return out
	if egg:
		_knock_clock = _tick(_knock_clock, delta, KNOCK_EVERY, wobbling and alive, out, KNOCK, 1.0)
		_remember(in_air, delta)
		return out
	if alive:
		if in_air and flapping and _crossed(_last_flap, flap_phase, PI * 0.5):
			out.append([WING, 1.0])
		if on_ground and speed > STEP_MIN_SPEED:
			var loud := clampf(speed / 8.0, 0.35, 1.0)
			# One footfall as each of the four feet lands (DragonGait).
			for _leg: StringName in DragonGait.footfalls(_last_walk / TAU, walk_phase / TAU, run):
				out.append([STEP, loud])
		if mode == DragonMode.SWIM and _last_mode == DragonMode.SWIM and _crossed(_last_walk, walk_phase, PI * 0.5):
			out.append([PADDLE, 0.6])
		if on_ground and _last_mode == DragonMode.AIR and _fall_speed > LAND_MIN_FALL:
			out.append([LAND, clampf(_fall_speed / 15.0, 0.3, 1.0)])
		if mode == DragonMode.SWIM and _last_mode != DragonMode.SWIM:
			out.append([SPLASH, clampf(maxf(_fall_speed, speed) / 12.0, 0.4, 1.0)])
	_dig_clock = _tick(_dig_clock, delta, DIG_EVERY, digging and alive, out, DIG, 1.0)
	_chomp_clock = _tick(_chomp_clock, delta, CHOMP_EVERY, eating and alive, out, CHOMP, 0.8)
	_breath_clock = _tick(_breath_clock, delta, BREATH_EVERY, breathing and alive, out, BREATH, 1.0)
	if _rose(&"bite", biting and alive):
		out.append([BITE, 1.0])
	if _rose(&"claw", clawing and alive):
		out.append([CLAW, 1.0])
	if _rose(&"tail", tailing and alive):
		out.append([CLAW, 0.8])
	if _rose(&"gust", gusting and alive):
		out.append([WING, 1.0])
		out.append([CLAW, 0.6])
	if _rose(&"display", displaying and alive):
		out.append([CALL, 1.0])
	if _rose(&"dead", dead):
		out.append([DEATH, 1.0])
	_hurt_rest = maxf(_hurt_rest - delta, 0.0)
	if health >= 0.0 and _last_health >= 0.0 and alive:
		var lost := _last_health - health
		if lost >= HURT_MIN and _hurt_rest <= 0.0:
			out.append([HURT, clampf(0.4 + lost / 30.0, 0.4, 1.0)])
			_hurt_rest = HURT_EVERY
	_remember(in_air, delta)
	return out


func _advance_phases(delta: float) -> void:
	flap_phase = fmod(flap_phase + delta * TAU * DragonAnimator.FLAP_RATE, TAU)
	if mode == DragonMode.SWIM:
		walk_phase += delta * TAU * (0.6 + speed * 0.12)
	elif mode == DragonMode.GROUND:
		run = DragonGait.run_amount(speed)
		walk_phase += delta * TAU * DragonGait.stride_rate(speed, DragonGait.DEFAULT_LEG, run)
	walk_phase = fmod(walk_phase, TAU)


func _remember(in_air: bool, delta: float) -> void:
	_last_flap = flap_phase
	_last_walk = walk_phase
	# The fall speed is the recent peak in the air, fading by FALL_FADE:
	# touching down stops the fall a tick or two before the mode changes.
	if in_air or mode == DragonMode.SWIM:
		_fall_speed = maxf(maxf(-vertical_speed, 0.0), _fall_speed - FALL_FADE * delta)
	elif mode == DragonMode.GROUND and _last_mode != DragonMode.AIR:
		_fall_speed = 0.0
	_last_mode = mode
	_last_health = health
	_was[&"dead"] = dead
	_was[&"bite"] = biting and not dead
	_was[&"claw"] = clawing and not dead
	_was[&"tail"] = tailing and not dead
	_was[&"gust"] = gusting and not dead
	_was[&"display"] = displaying and not dead


## True when `now` is set and was not last frame.
func _rose(key: StringName, now: bool) -> bool:
	return now and not bool(_was.get(key, false))


## A repeating cue: given at once when `on` starts, then every `every` s;
## never more often, also when `on` flickers (a dig target that comes and
## goes).
func _tick(clock: float, delta: float, every: float, on: bool, out: Array, cue: StringName, loud: float) -> float:
	if not on:
		return maxf(clock - delta, 0.0)
	if clock <= 0.0:
		out.append([cue, loud])
		return every
	return clock - delta


## Whether a phase moving forward from `from` to `to` (radians, wrapped to
## 0..TAU) passed `mark`.
static func _crossed(from: float, to: float, mark: float) -> bool:
	if is_equal_approx(from, to):
		return false
	if to >= from:
		return from < mark and mark <= to
	return mark > from or mark <= to

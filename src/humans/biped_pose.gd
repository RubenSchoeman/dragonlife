class_name BipedPose
extends RefCounted
## The pose of a human (biped) body for one frame: how far each leg and arm
## swings and how the torso leans and turns. Plain class so the swings are
## unit-tested; CreatureView applies it. Angles in radians. A leg or arm
## turned by a positive `x` swings forward (toward −Z). See
## docs/design/humans.md, "Body and animation".

## Parts of one attack swing (fractions of `attack_interval`): wind up,
## strike, recover.
const WIND := 0.5
const STRIKE := 0.15
## Arm angles of a swing (sword, axe, bow): over the shoulder, at the end of
## the strike.
const SWING_UP := 2.6
const SWING_DOWN := 0.55
## A spear (and a lance thrust inside castle walls): held forward, drawn back, thrust (and how far the arm reaches).
const SPEAR_HOLD := 1.2
const SPEAR_BACK := 0.85
const SPEAR_THRUST := 1.55
const SPEAR_REACH := 0.28
## Shooting a bow (one cycle = the missile's cooldown): the bow arm (right)
## held out, the string hand drawn up to the face until BOW_RELEASE, a
## snap as it lets go, then down to the quiver for the next arrow. The body
## stands side-on.
const BOW_RELEASE := 0.4
const BOW_SNAP := 0.12
const BOW_ARM := 1.45
const BOW_DRAWN := 1.5
const BOW_LOOSE := 0.95
const BOW_QUIVER := 0.55
const BOW_TWIST := 0.4
## The shield arm while fighting: raised to the chest, the shield facing
## forward and a little up.
const SHIELD_UP := 0.5

## Blocking (a human player): the shield held high before the face, the
## weapon arm across the body.
const GUARD_SHIELD := 1.25
const GUARD_WEAPON := 1.0
## A crossbow at the shoulder: both arms forward.
const CROSSBOW_AIM := 1.45

## Riding (MountRules): thighs forward and spread round the horse's
## barrel, hands forward at the reins.
const RIDE_LEGS := 0.55
const RIDE_SPREAD := 0.45
const RIDE_ARMS := 0.6
## A lance is carried tipped up while riding; couched for the charge (over
## this speed, m/s): the arm down and back so the lance lies level, the
## shield up, the body leaning in.
const COUCH_SPEED := 6.0
const LANCE_CARRY := 0.6
const LANCE_COUCH := 0.05
const COUCH_LEAN := -0.35

## Working (a farmer): bent forward this much, arms forward and swinging
## through ± WORK_SWING, feet apart; one stroke takes WORK_STROKE s.
const WORK_LEAN := -0.45
const WORK_ARMS := 0.9
const WORK_SWING := 0.45
const WORK_STANCE := 0.2
const WORK_STROKE := 1.1

## Legs (x), and spread apart (z, each outward; riding).
var leg_l := 0.0
var leg_r := 0.0
var spread := 0.0
## Arms (x), and the right arm pushed forward (m, spear thrust).
var arm_l := 0.0
var arm_r := 0.0
var reach_r := 0.0
## Torso: lean (x; negative = forward) and turn (y; positive = left).
var lean := 0.0
var twist := 0.0


## `phase`: the walk cycle (rad), `speed` and `walk_speed` (m/s),
## `attack_t`: where in the swing (0..1) while `attacking`, `weapon`
## (HumanDef.WEAPONS), `shield`: whether the left arm holds one,
## `shooting`: drawing and loosing a bow (`attack_t`: where in one shot).
static func at(phase: float, speed: float, walk_speed: float, attack_t: float, attacking: bool,
		weapon: StringName = &"sword", shield: bool = false, shooting: bool = false) -> BipedPose:
	var p := BipedPose.new()
	var walk := clampf(speed / maxf(walk_speed, 0.1), 0.0, 1.0)
	var running := speed > walk_speed * 1.5
	var amount := walk * (0.8 if running else 0.45)
	p.leg_l = sin(phase) * amount
	p.leg_r = -p.leg_l
	# Arms swing against their own side's leg.
	p.arm_l = -p.leg_l * 0.8
	p.arm_r = -p.leg_r * 0.8
	p.lean = -0.18 * clampf((speed - walk_speed * 1.5) / maxf(walk_speed * 2.0, 0.1), 0.0, 1.0) if running else 0.0
	if not attacking:
		return p
	# Feet planted in a stance unless it moves.
	if walk < 0.2:
		p.leg_l = 0.25
		p.leg_r = -0.2
	if shield:
		p.arm_l = SHIELD_UP
	var t := fposmod(attack_t, 1.0)
	if shooting and weapon == &"crossbow":
		_aim_crossbow(p)
	elif shooting:
		_shoot(p, t)
	elif weapon == &"spear" or weapon == &"lance" or weapon == &"pitchfork":
		_thrust(p, t)
	else:
		_swing(p, t)
	return p


## Field or yard work (a farmer's Creature.State.WORK; `t` 0..1 through
## one stroke): bent over, feet apart, both arms driving the tool down and
## drawing it back.
static func work(t: float) -> BipedPose:
	var p := BipedPose.new()
	var stroke := sin(t * TAU)
	p.leg_l = WORK_STANCE
	p.leg_r = -WORK_STANCE
	p.lean = WORK_LEAN + 0.12 * stroke
	p.arm_r = WORK_ARMS + WORK_SWING * stroke
	p.arm_l = WORK_ARMS * 0.8 + WORK_SWING * stroke
	return p


## Raises the guard on a pose (a human player blocking).
static func guard(p: BipedPose, shield: bool) -> void:
	p.arm_l = GUARD_SHIELD if shield else GUARD_WEAPON
	p.arm_r = GUARD_WEAPON
	p.reach_r = 0.0


## A crossbow held at the shoulder, aimed.
static func _aim_crossbow(p: BipedPose) -> void:
	p.arm_l = CROSSBOW_AIM
	p.arm_r = CROSSBOW_AIM
	p.twist = 0.0


## Seated on a horse (`gallop`: 0..1 of a full gallop, `phase`: the
## horse's stride, for a bob of the body); swings and shots as on foot.
static func riding(phase: float, gallop: float, attack_t: float, attacking: bool,
		weapon: StringName = &"sword", shield: bool = false, shooting: bool = false, couched: bool = false) -> BipedPose:
	var p := BipedPose.new()
	p.leg_l = RIDE_LEGS
	p.leg_r = RIDE_LEGS
	p.spread = RIDE_SPREAD
	p.arm_l = RIDE_ARMS
	p.arm_r = RIDE_ARMS
	p.lean = -0.25 * clampf(gallop, 0.0, 1.0) + sin(phase * 2.0) * 0.05 * clampf(gallop, 0.0, 1.0)
	if weapon == &"lance" and not attacking:
		p.arm_r = LANCE_CARRY
		if couched:
			p.arm_r = LANCE_COUCH
			p.lean = COUCH_LEAN + sin(phase * 2.0) * 0.04
			if shield:
				p.arm_l = SHIELD_UP
		return p
	if not attacking:
		return p
	if shield:
		p.arm_l = SHIELD_UP
	var t := fposmod(attack_t, 1.0)
	if shooting:
		_shoot(p, t)
	elif weapon == &"spear" or weapon == &"lance":
		_thrust(p, t)
	else:
		_swing(p, t)
	return p


## Bow out, string drawn to the face, a snap as it lets go, a hand to the
## quiver.
static func _shoot(p: BipedPose, t: float) -> void:
	p.arm_r = BOW_ARM
	p.twist = BOW_TWIST
	if t < BOW_RELEASE:
		p.arm_l = lerpf(BOW_QUIVER, BOW_DRAWN, _ease(t / BOW_RELEASE))
	elif t < BOW_RELEASE + BOW_SNAP:
		var k := (t - BOW_RELEASE) / BOW_SNAP
		p.arm_l = lerpf(BOW_DRAWN, BOW_LOOSE, sqrt(k))
		p.lean = 0.06 * (1.0 - k)
	else:
		p.arm_l = lerpf(BOW_LOOSE, BOW_QUIVER, _ease((t - BOW_RELEASE - BOW_SNAP) / (1.0 - BOW_RELEASE - BOW_SNAP)))


## Over the shoulder, a fast chop down, back to rest.
static func _swing(p: BipedPose, t: float) -> void:
	if t < WIND:
		var k := _ease(t / WIND)
		p.arm_r = lerpf(0.0, SWING_UP, k)
		p.twist = lerpf(0.0, -0.3, k)
		p.lean = lerpf(0.0, 0.08, k)
	elif t < WIND + STRIKE:
		var k := (t - WIND) / STRIKE
		p.arm_r = lerpf(SWING_UP, SWING_DOWN, k * k)
		p.twist = lerpf(-0.3, 0.25, k)
		p.lean = lerpf(0.08, -0.15, k)
	else:
		var k := _ease((t - WIND - STRIKE) / (1.0 - WIND - STRIKE))
		p.arm_r = lerpf(SWING_DOWN, 0.0, k)
		p.twist = lerpf(0.25, 0.0, k)
		p.lean = lerpf(-0.15, 0.0, k)


## Drawn back, a fast thrust forward, back to holding.
static func _thrust(p: BipedPose, t: float) -> void:
	if t < WIND:
		var k := _ease(t / WIND)
		p.arm_r = lerpf(SPEAR_HOLD, SPEAR_BACK, k)
		p.reach_r = lerpf(0.0, -0.12, k)
		p.twist = lerpf(0.0, -0.2, k)
	elif t < WIND + STRIKE:
		var k := (t - WIND) / STRIKE
		p.arm_r = lerpf(SPEAR_BACK, SPEAR_THRUST, k)
		p.reach_r = lerpf(-0.12, SPEAR_REACH, k * k)
		p.twist = lerpf(-0.2, 0.2, k)
		p.lean = lerpf(0.0, -0.15, k)
	else:
		var k := _ease((t - WIND - STRIKE) / (1.0 - WIND - STRIKE))
		p.arm_r = lerpf(SPEAR_THRUST, SPEAR_HOLD, k)
		p.reach_r = lerpf(SPEAR_REACH, 0.0, k)
		p.twist = lerpf(0.2, 0.0, k)
		p.lean = lerpf(-0.15, 0.0, k)


static func _ease(k: float) -> float:
	return k * k * (3.0 - 2.0 * k)

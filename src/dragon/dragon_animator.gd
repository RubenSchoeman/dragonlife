class_name DragonAnimator
extends RefCounted
## Procedural animation. Set the state fields, call `update(delta)`, then read
## `rotations` (bone name -> rotation from rest) and the body lean values.
## Plain class: no nodes, no animation files. See docs/design/dragon.md.
##
## Rotation axes (model space, forward -Z): +X pitches a part up / swings a
## hanging limb forward, +Y turns left, +Z rolls the right side up.

const FLAP_RATE := 1.25  # wing beats per second
const NECK_SHARE := [0.25, 0.25, 0.25]  # of the look angle; the head takes the rest
## How far the head turns toward the aim, from the chest (rad): to each side,
## up and down (docs/design/gecko_climb.md, "The head follows the aim").
const LOOK_YAW_MAX := 2.1
const LOOK_PITCH_MAX := 1.3
const LOOK_PITCH_DOWN := 1.0
## Looking further round than this gives up and faces forward again.
const LOOK_GIVE_UP := 2.8
const DIG_RATE := 2.0  # claw rakes per second
## How far a dead dragon rolls onto its side (rad, +Z rolls the right side up).
const DEAD_ROLL := 1.45
## How far a displaying dragon rears up (rad), and how high its wings go.
const DISPLAY_REAR := 0.6
const DISPLAY_WING_UP := 0.75
## A gust opens the folded wings in this share of the usual time.
const GUST_OPEN := 0.35
## Cat gaits (DragonGait): how far a leg swings fore and aft (rad) walking
## and galloping, and how far it folds while it swings forward.
const LEG_REACH_WALK := 0.45
const LEG_REACH_RUN := 0.6
const LEG_FOLD_WALK := 1.0
const LEG_FOLD_RUN := 1.3
## A galloping dragon's back bends (chest against hips), its body rocks nose
## up and down and rises once a stride (rad, rad, m). Mild, like a house cat.
const SPINE_FLEX := 0.06
## Walking, a planted foot stays put on the ground and the leg bends to
## reach it (two-bone IK); it travels at most this far fore or aft of its
## rest spot (leg lengths), lifts this high in the swing (leg lengths:
## fore, hind), curls its toes under this far (rad: fore, hind) and rolls
## onto its toes this far before it leaves the ground (rad).
const WALK_REACH := 0.62
const WALK_LIFT := [0.13, 0.1]
const WALK_CURL := [1.1, 0.7]
const WALK_ROLL := 0.45
## Walking, the shoulders swing round with the fore legs (chest yaw, rad)
## and the body leans onto the side that bears the weight (roll, rad).
const WALK_SHOULDER := 0.06
const WALK_SWAY := 0.03
const GALLOP_ROCK := 0.05
const GALLOP_BOB := 0.06
## A walking body dips a little as each foot takes the weight (m).
const WALK_BOB := 0.03
## Share of the gallop's rock the neck takes out, so the head stays steady.
const HEAD_STEADY := 0.8
## The head nods with the stride, so it looks heavy: down as a fore foot
## lands (twice a stride walking, once galloping), up as it pushes off.
## Whole nod (rad, each way) walking and galloping, shared down the neck
## (NOD_SHARE: neck1..3, head), each bone a little later than the one
## before it (NOD_LAG, of a stride), so the weight swings through the neck.
const NOD_WALK := 0.07
const NOD_RUN := 0.16
const NOD_SHARE := [0.3, 0.25, 0.2, 0.25]
const NOD_LAG := 0.03
## How fast (1/s) the drawn climbing body turns onto the surface's frame.
const CLIMB_TURN := 8.0
## Topping out over a ledge, the body turns and leans this many times faster
## (the haul is slow enough that it lies flat before it stands; 2.5 looked
## snappy to the owner).
const MANTLE_TURN := 1.5

# --- State, set by the owner before update() ---
var mode: int = DragonMode.GROUND
## Horizontal speed, m/s.
var speed := 0.0
var vertical_speed := 0.0
## Slope of the ground along the heading under the legs (rad, + uphill),
## while standing or walking.
var ground_pitch := 0.0
## Climbing: how steeply the body lies on the surface it holds (rad; π/2 on
## a wall). See docs/design/climbing.md.
var climb_pitch := PI * 0.5
## Climbing: the body's orientation lying on the surface, in the node's
## frame (ClimbPose.body_basis turned by the yaw), when `has_climb_basis`;
## else a pitch of `climb_pitch` about +X. docs/design/gecko_climb.md.
var climb_basis := Basis.IDENTITY
var has_climb_basis := false
## Climbing: leg -> how much further (m) the surface under that foot lies than
## the flat plane through the held surface (a hollow +, a bulge -), and how
## far the spine bends over the curve (rad, + the chest pitched up off it).
var climb_feet := {}
var climb_bend := 0.0
## Resting still on a surface; asleep there (docs/design/gecko_climb.md).
var resting := false
var sleeping := false
## Hopping over a ledge at the top of a climb: the body turns onto the ledge
## quickly, so it lies flat as it lands.
var mantling := false
## Climbing: the way it moves over the surface, in body space as
## Vector2(across, up the body), m/s (ClimbPose.motion_on).
var climb_move := Vector2.ZERO
## Climbing: how far the surface is from the body's axis (m); below zero,
## the body capsule's radius and DragonClimb.HOLD.
var climb_reach := -1.0
var flapping := false
## Scratching at the ground with the front claws.
var digging := false
## Head down to the ground or water, eating or drinking.
var eating := false
## Lying dead on its side (overrides everything else).
var dead := false
## Bite animation running; Mouse 1 held (jaws shut on something); claw strike;
## tail sweep.
var biting := false
var gripping := false
var clawing := false
var tailing := false
## Wing gust.
var gusting := false
## Breathing an ability: jaw held open.
var breathing := false
## Wings tucked in (a stoop).
var tucked := false
## Courtship display: reared up, wings spread high, head up, calling.
var displaying := false
## Yaw rate in rad/s; positive turns left.
var turn_rate := 0.0
## Where to look, in the drawn body's frame (rad; `look_in`). Positive yaw
## is left, positive pitch up.
var look_yaw := 0.0
var look_pitch := 0.0
## How far the neck is pulled in to keep the snout out of the terrain
## (0..1, HeadClearance; the local player's camera sets it).
var head_pull := 0.0

# --- Output ---
var rotations := {}
## Bone name -> local position, for the bones that move rather than turn
## (the wing membrane's trailing corners, drawn in as it pleats).
var positions := {}
var body_pitch := 0.0
var body_roll := 0.0
## Vertical offset of the body in metres.
var body_bob := 0.0
## Size of the whole wing (applied to the arm bones); below 1 when folded.
var wing_scale := 1.0
## Where the drawn body is moved to from its place (model space, m): the
## strikes' lunges and a flinch. Only the look; the dragon stays put.
var body_shift := Vector3.ZERO
## The fore leg the next claw swipe uses: +1 right, -1 left (it flips with
## every swipe; the first is the right).
var claw_side := -1.0
## The side the next tail sweep is cocked to: +1 right, -1 left (it flips
## with every sweep; the first is cocked to the right).
var tail_side := -1.0

var _def: DragonDef
var _time := 0.0
var _walk_phase := 0.0
var _flap_phase := 0.0
var _air := 0.0
var _swim := 0.0
var _fold := 1.0
## Each wing joint's fold (arm, forearm, finger), from `_fold` and the tuck.
var _joints := Vector3.ONE
var _tuck := 0.0
var _flap := 0.0
var _gait := 0.0
## 0 walking .. 1 galloping (DragonGait.run_amount).
var _run := 0.0
## The chest's bend against the hips (rad, + nose up).
var _spine := 0.0
## The body's smoothed pitch before the gallop's rock.
var _lean := 0.0
## The gallop's rock of the body (rad, + nose up).
var _rock := 0.0
## The body's smoothed bank before the walk's sway.
var _bank := 0.0
## The chest's swing round with the fore legs (rad, + turns left).
var _shoulder := 0.0
## Each leg's rest bones in the leg's plane, as Vector2(y, z): top, knee,
## ankle and toe.
var _leg_rest := {}
var _dig := 0.0
var _eat := 0.0
var _dead := 0.0
## Seconds into the running bite / claw strike (AttackPose), -1 when none.
var _bite_t := -1.0
var _claw_t := -1.0
var _tail_t := -1.0
var _gust_t := -1.0
var _was_biting := false
var _was_clawing := false
var _was_tailing := false
var _was_gusting := false
## Hit-stop: real seconds left with the clock nearly stopped.
var _hold := 0.0
## The impact lunge (m) and its age (s); the flinch's push direction
## (model space, away from the blow), amount (0..1) and age.
var _lunge := 0.0
var _lunge_age := INF
var _flinch_dir := Vector3.BACK
var _flinch := 0.0
var _flinch_age := INF
var _cling := 0.0
## The climbing orientation drawn (eased toward the target's, so a curve or a
## corner turns the body smoothly).
var _climb_q := Quaternion.IDENTITY
var _bend := 0.0
var _rest := 0.0
var _sleep := 0.0
## Climbing: how far the drawn body comes in toward the surface (m).
var _hug := 0.0
## Climbing: the spine's side-to-side bend (ClimbPose.wave).
var _wave := 0.0
var _display := 0.0
var _tail_swing := 0.0
var _head_yaw := 0.0
var _head_pitch := 0.0
## Each wing's folded rotations (WingFold): tag -> [arm, forearm, hand].
var _folded := {}
## Each wing's half-open rotations (WingFold.half_rotations).
var _half := {}
## Where each joint passes its half-open pose (WingFold.half_split).
var _split := {}
## Each membrane corner's [rest, pleated] local position (WingFold.pleats).
var _pleats := {}
## Rest offsets (from the parent) of neck2, neck3 and the head: shrunk by
## HeadClearance.neck_scale while the neck is pulled in.
var _neck_rest := {}


func _init(def: DragonDef = null) -> void:
	_def = def if def != null else DragonDef.new()
	var rig := DragonRig.new(_def)
	for leg: StringName in DragonRig.LEGS:
		var at := []
		for part: String in ["upper", "lower", "foot"]:
			var p := rig.position_of(StringName("leg_%s_%s" % [leg, part]))
			at.append(Vector2(p.y, p.z))
		var toe: Vector3 = rig.points[StringName("leg_%s_toe" % leg)]
		at.append(Vector2(toe.y, toe.z))
		_leg_rest[leg] = at
	for side: float in [-1.0, 1.0]:
		_folded["l" if side < 0.0 else "r"] = WingFold.folded_rotations(rig, _def, side)
		var tag := "l" if side < 0.0 else "r"
		_half[tag] = WingFold.half_rotations(rig, side)
		var splits: Array[float] = []
		for i in 3:
			# From the gliding spread (arm a little up, the rest level).
			var spread := _wing_rotation(side, 0.1 if i == 0 else 0.0, 0.0, 0.0)
			splits.append(WingFold.half_split(spread, _half[tag][i], _folded[tag][i]))
		_split[tag] = splits
		_pleats.merge(WingFold.pleats(rig, side))
	for i in range(1, DragonRig.NECK_BONES + 1):
		var bone := StringName("neck%d" % (i + 1)) if i < DragonRig.NECK_BONES else &"head"
		_neck_rest[bone] = rig.local_position(rig.index(bone))
	update(0.0)


## How folded the wings are: 1 = folded on the back, 0 = spread.
func wing_fold() -> float:
	return _fold


## How folded each wing joint is now (arm, forearm, finger; 1 = folded):
## they open in turn, shoulder first (WingFold.joint_folds).
func wing_joint_folds() -> Vector3:
	return _joints


## The yaw the neck and head currently add up to (rad, relative to the body).
func head_yaw() -> float:
	return _head_yaw


func head_pitch() -> float:
	return _head_pitch


## How hard the wings are beating, 0..1 (eases in and out; grass).
func flap_amount() -> float:
	return _flap


## Wing-beat phase (rad): the down-stroke begins at PI / 2 (sounds).
func flap_phase() -> float:
	return _flap_phase


## Stride phase (rad): one whole stride of all four legs is TAU; each
## foot comes down at TAU × DragonGait.offset(leg, run_amount()) (sounds).
func walk_phase() -> float:
	return _walk_phase


## 0 walking .. 1 galloping.
func run_amount() -> float:
	return _run


## A blow landed (docs/design/attack_anims.md): an extra forward lunge of
## `metres` (model space) easing out.
func impact_lunge(metres: float) -> void:
	_lunge = metres
	_lunge_age = 0.0


## Hit-stop: for `seconds` (real time) the clock runs at
## ImpactRules.STOP_RATE, so the pose hangs at the moment of impact.
func hold(seconds: float) -> void:
	_hold = maxf(_hold, seconds)


## Struck: the body jolts toward `away` (model space, away from the blow)
## by `amount` (0..1), and the head is thrown back.
func flinch(away: Vector3, amount: float) -> void:
	var flat := Vector3(away.x, 0.0, away.z)
	_flinch_dir = flat.normalized() if flat.length() > 0.01 else Vector3.BACK
	_flinch = clampf(amount, 0.0, 1.0)
	_flinch_age = 0.0


## True while the hit-stop holds.
func is_held() -> bool:
	return _hold > 0.0


## Seconds into the running bite / claw strike, or -1.
func bite_time() -> float:
	return _bite_t


func claw_time() -> float:
	return _claw_t


func tail_time() -> float:
	return _tail_t


func gust_time() -> float:
	return _gust_t


## Seconds into the running strike of `kind` (AttackPose.Kind), or -1.
func strike_time(kind: int) -> float:
	match kind:
		AttackPose.Kind.BITE:
			return _bite_t
		AttackPose.Kind.CLAW:
			return _claw_t
		AttackPose.Kind.GUST:
			return _gust_t
	return _tail_t


func update(delta: float) -> void:
	if _hold > 0.0:
		_hold = maxf(_hold - delta, 0.0)
		delta *= ImpactRules.STOP_RATE
	_time += delta
	var in_air := mode == DragonMode.AIR
	var in_water := mode == DragonMode.SWIM
	_air = move_toward(_air, 1.0 if in_air else 0.0, delta * 3.0)
	_swim = move_toward(_swim, 1.0 if in_water else 0.0, delta * 2.5)
	# A gust on the ground throws the wings open fast for its stroke.
	var gust_open := _gust_t >= 0.0 and not dead
	_fold = move_toward(_fold, 0.0 if in_air or (displaying and not dead) or gust_open else 1.0,
			delta / (WingFold.FOLD_SECONDS * (GUST_OPEN if gust_open else 1.0)))
	_flap = move_toward(_flap, 1.0 if flapping and in_air else 0.0, delta * 4.0)
	_tuck = move_toward(_tuck, 1.0 if tucked and in_air and not dead else 0.0, delta * 5.0)
	_flap_phase = fmod(_flap_phase + delta * TAU * FLAP_RATE, TAU)
	_dig = move_toward(_dig, 1.0 if digging and not in_air else 0.0, delta * 6.0)
	_eat = move_toward(_eat, 1.0 if eating and not in_air else 0.0, delta * 3.0)
	_dead = move_toward(_dead, 1.0 if dead else 0.0, delta * 1.5)
	# Each strike runs its whole course from the moment it is seen to start.
	if biting and not _was_biting:
		_bite_t = 0.0
	if clawing and not _was_clawing:
		_claw_t = 0.0
		claw_side = -claw_side
	if tailing and not _was_tailing:
		_tail_t = 0.0
		tail_side = -tail_side
	if gusting and not _was_gusting:
		_gust_t = 0.0
	_was_biting = biting
	_was_clawing = clawing
	_was_tailing = tailing
	_was_gusting = gusting
	_bite_t = _advance(_bite_t, delta, AttackPose.BITE_SECONDS)
	_claw_t = _advance(_claw_t, delta, AttackPose.CLAW_SECONDS)
	_tail_t = _advance(_tail_t, delta, AttackPose.TAIL_SECONDS)
	_gust_t = _advance(_gust_t, delta, AttackPose.GUST_SECONDS)
	_lunge_age += delta
	_flinch_age += delta
	_cling = move_toward(_cling, 1.0 if mode == DragonMode.CLING else 0.0, delta * 4.0)
	_display = move_toward(_display, 1.0 if displaying and not in_air and not dead else 0.0, delta * 4.0)
	if dead:
		# No more wing beats or strides.
		_flap = move_toward(_flap, 0.0, delta * 4.0)
		_gait = move_toward(_gait, 0.0, delta * 4.0)
		_fold = move_toward(_fold, 1.0, delta / WingFold.FOLD_SECONDS)

	var gait_target := 0.0
	var run_target := 0.0
	if in_water:
		gait_target = 0.55
		_walk_phase += delta * TAU * (0.6 + speed * 0.12)
	elif mode == DragonMode.CLING:
		# Crawling: the stride follows the motion over the surface.
		var crawl := climb_move.length()
		gait_target = clampf(crawl / 1.5, 0.0, 1.0)
		_walk_phase += delta * TAU * _crawl_stride().x
	elif not in_air:
		gait_target = clampf(speed / 2.5, 0.0, 1.0)
		run_target = DragonGait.run_amount(speed, _def.walk_speed, _def.run_speed)
		# Strides get longer with speed, so a run is not a blur of legs.
		_walk_phase += delta * TAU * DragonGait.stride_rate(speed, _def.leg_length, _run)
	_run = move_toward(_run, run_target, delta * 2.0)
	_walk_phase = fmod(_walk_phase, TAU)
	if not dead:
		_gait = move_toward(_gait, gait_target, delta * 4.0)

	var ease := 1.0 - exp(-delta * 2.0) if delta > 0.0 else 1.0
	_rest = lerpf(_rest, 1.0 if (resting or sleeping) and mode == DragonMode.CLING else 0.0, ease)
	_sleep = lerpf(_sleep, 1.0 if sleeping else 0.0, ease)
	_hug = (ClimbPose.hug(_reach(), _def.body_radius) + ClimbPose.REST_SINK * _rest) * _cling
	_body(delta, in_air)
	_legs()
	_wings()
	_tail(delta)
	_neck(delta)
	_strike()
	if _dead > 0.0:
		_lie_dead()


func _body(delta: float, in_air: bool) -> void:
	# On the ground the body lies along the slope.
	var pitch := ground_pitch * (1.0 - _air - _swim)
	var roll := turn_rate * 0.03
	if in_air:
		# The whole body follows the flight path, straight down in a stoop.
		var path_speed := Vector2(speed, vertical_speed).length()
		pitch = clampf(atan2(vertical_speed, maxf(speed, 0.5)), -1.5, 0.9) * clampf(path_speed / 4.0, 0.0, 1.0)
		# Rear up when flapping on the spot.
		pitch += 0.4 * _flap * (1.0 - clampf(speed / 10.0, 0.0, 1.0))
		# Banked into a turn: the bank a turn this tight needs at this speed
		# (gravity × tan(bank) = turn rate × speed), so others see it too.
		var g := _def.gravity if _def != null else 22.0
		roll = clampf(atan(turn_rate * maxf(path_speed, 5.0) / g), -1.2, 1.2)
	# Galloping: the front rises after the fore feet push off and dips as
	# they land again.
	var stride := _walk_phase / TAU
	var ground := 1.0 - _air - _swim
	var bound := _run * _gait * ground
	# Climbing: the belly on the surface it holds.
	pitch = lerpf(pitch, climb_pitch, _cling)
	var climb_target := Quaternion(climb_basis.orthonormalized()) if has_climb_basis else Quaternion(Vector3.RIGHT, climb_pitch)
	var turn := CLIMB_TURN * (MANTLE_TURN if mantling else 1.0)
	_climb_q = climb_target if _cling < 0.05 or delta <= 0.0 else _climb_q.slerp(climb_target, 1.0 - exp(-delta * turn))
	# Displaying: reared up on the hind legs.
	pitch = lerpf(pitch, DISPLAY_REAR, _display)
	var blend := 1.0 - exp(-delta * 5.0)
	# Topping out the lean follows fast too, so the body does not rear up
	# on its hind legs as it stands on the ledge.
	_lean = lerpf(_lean, pitch, 1.0 - exp(-delta * 5.0 * (MANTLE_TURN if mantling else 1.0)))
	_rock = GALLOP_ROCK * cos(TAU * (stride - 0.1)) * bound * (1.0 - _cling) * (1.0 - _display)
	body_pitch = _lean + _rock
	_bank = lerpf(_bank, roll, blend)
	# Walking: the body leans onto the side bearing the weight (the left side
	# dips while the left legs swing), and the shoulders swing round with the
	# fore legs (back as the left fore foot lands).
	var stroll := (1.0 - _run) * _gait * ground * (1.0 - _dead) * (1.0 - _cling)
	body_roll = _bank + WALK_SWAY * cos(TAU * (stride - 0.95)) * stroll
	_shoulder = -WALK_SHOULDER * cos(TAU * (stride - DragonGait.offset(&"fl", 0.0))) * stroll
	# Walking: a small dip as each of the four feet takes the weight.
	# Galloping: one rise a stride, between the fore feet leaving the ground
	# and the hind feet landing.
	var walk_bob := WALK_BOB * (0.5 + 0.5 * cos(TAU * 4.0 * (stride - 0.125)))
	var gallop_bob := GALLOP_BOB * (0.5 + 0.5 * cos(TAU * (stride + 0.02)))
	body_bob = lerpf(walk_bob, gallop_bob, _run) * _gait * ground * (1.0 - _cling) \
			+ sin(_time * 1.7) * 0.07 * _swim \
			+ -sin(_flap_phase) * 0.18 * _flap
	# The back arches while the legs gather under the body (hind feet landing)
	# and straightens as they stretch out (fore feet landing).
	_spine = -SPINE_FLEX * cos(TAU * (stride - 0.05)) * bound * (1.0 - _dead)
	# Crawling: the spine bends side to side with the stride, like a lizard's.
	_wave = ClimbPose.wave(stride, _gait * _cling * (1.0 - _dead))
	_bend = lerpf(_bend, climb_bend * _cling, blend)
	rotations[&"hips"] = Quaternion(Vector3.UP, -_wave * ClimbPose.WAVE_HIPS) * Quaternion(Vector3.RIGHT, -_bend * 0.5)
	rotations[&"chest"] = Quaternion(Vector3.UP, _shoulder + _wave * (1.0 + ClimbPose.WAVE_HIPS)) * Quaternion(Vector3.RIGHT, _spine + _bend)


## The look direction `dir` (world) in the frame of a body whose
## orientation is `body` (world): Vector2(yaw + left, pitch + up) for the
## neck.
static func look_in(body: Basis, dir: Vector3) -> Vector2:
	var d := body.orthonormalized().inverse() * dir
	return CameraFrame.angles_of(d)


## The drawn body's orientation (the pivot's basis, in the node's frame):
## its pitch and roll, turned onto the climbing orientation as it clings.
func pose_basis() -> Basis:
	var free := Quaternion(Basis.from_euler(Vector3(body_pitch, 0.0, body_roll)))
	if _cling <= 0.0:
		return Basis(free)
	return Basis(free.slerp(_climb_q, _cling))


## How far the held surface is from the body's axis (m).
func _reach() -> float:
	return climb_reach if climb_reach >= 0.0 else _def.body_radius * 1.4 + DragonClimb.HOLD


## A strike clock `t` moved on by `delta`; -1 once past `seconds` (or idle).
static func _advance(t: float, delta: float, seconds: float) -> float:
	if t < 0.0:
		return -1.0
	t += delta
	return t if t < seconds else -1.0


## Bite (wind-up: head back, jaw wide; snap: the body lunges, the head
## drives down, the jaw shuts; follow-through), grip (jaw shut, head low),
## claw (a fore leg, left and right in turn, cocked high and out, then
## swept down and across with the chest turning into it), the impact
## lunge and the flinch. See docs/design/attack_anims.md.
func _strike() -> void:
	# Climbing: the drawn body lies in close to the surface (its belly is -Y,
	# turned by the body's pitch).
	body_shift = pose_basis() * Vector3.DOWN * _hug
	var live := _dead <= 0.0
	var bw := AttackPose.weights(AttackPose.Kind.BITE, _bite_t) if live else Vector2.ZERO
	var open := AttackPose.bite_jaw(_bite_t) if live else 0.0
	if breathing:
		open = maxf(open, 0.85)
	rotations[&"jaw"] = Quaternion(Vector3.RIGHT, -0.7 * open)
	var head: Quaternion = rotations.get(&"head", Quaternion.IDENTITY)
	rotations[&"head"] = head * Quaternion(Vector3.RIGHT, AttackPose.mix(AttackPose.BITE_HEAD, bw) - 0.25 * (1.0 if gripping else 0.0))
	if bw != Vector2.ZERO:
		var neck := Quaternion(Vector3.RIGHT, AttackPose.mix(AttackPose.BITE_NECK, bw))
		for i in DragonRig.NECK_BONES:
			var bone := StringName("neck%d" % (i + 1))
			rotations[bone] = (rotations.get(bone, Quaternion.IDENTITY) as Quaternion) * neck
		body_shift.z -= AttackPose.mix(AttackPose.BITE_LUNGE, bw)
		body_pitch += AttackPose.mix(AttackPose.BITE_PITCH, bw)
	var cw := AttackPose.weights(AttackPose.Kind.CLAW, _claw_t) if live else Vector2.ZERO
	var reach := cw.x + cw.y
	if reach > 0.001:
		var side := claw_side
		var leg := &"fr" if side > 0.0 else &"fl"
		var upper := StringName("leg_%s_upper" % leg)
		var lower := StringName("leg_%s_lower" % leg)
		# The pose between cocked and through, faded in from the walk's.
		var swing := AttackPose.mix(AttackPose.CLAW_SWING, cw) / reach
		var out := AttackPose.mix(AttackPose.CLAW_OUT, cw) / reach
		var bend := AttackPose.mix(AttackPose.CLAW_BEND, cw) / reach
		var fade := clampf(reach, 0.0, 1.0)
		rotations[upper] = (rotations.get(upper, Quaternion.IDENTITY) as Quaternion).slerp(
				Quaternion(Vector3.RIGHT, swing) * Quaternion(Vector3.BACK, side * out), fade)
		rotations[lower] = (rotations.get(lower, Quaternion.IDENTITY) as Quaternion).slerp(
				Quaternion(Vector3.RIGHT, bend), fade)
		rotations[&"chest"] = (rotations.get(&"chest", Quaternion.IDENTITY) as Quaternion) \
				* Quaternion(Vector3.UP, side * AttackPose.mix(AttackPose.CLAW_CHEST, cw))
		body_roll += side * AttackPose.mix(AttackPose.CLAW_ROLL, cw)
		body_shift.z -= AttackPose.mix(AttackPose.CLAW_LUNGE, cw)
	_tail_strike(AttackPose.weights(AttackPose.Kind.TAIL, _tail_t) if live else Vector2.ZERO)
	var gw := AttackPose.weights(AttackPose.Kind.GUST, _gust_t) if live else Vector2.ZERO
	if gw != Vector2.ZERO:
		body_pitch += AttackPose.mix(AttackPose.GUST_PITCH, gw)
		rotations[&"head"] = (rotations.get(&"head", Quaternion.IDENTITY) as Quaternion) \
				* Quaternion(Vector3.RIGHT, AttackPose.mix(AttackPose.GUST_HEAD, gw))
	body_shift.z -= _lunge * ImpactRules.jolt(_lunge_age, ImpactRules.LUNGE_SECONDS)
	var jolt := _flinch * ImpactRules.jolt(_flinch_age, ImpactRules.FLINCH_SECONDS)
	if jolt > 0.0:
		body_shift += _flinch_dir * ImpactRules.FLINCH_SHOVE * jolt
		# Struck from the front the nose goes up; from a side it leans away.
		body_pitch += ImpactRules.FLINCH_TURN * jolt * _flinch_dir.z
		body_roll -= ImpactRules.FLINCH_TURN * jolt * _flinch_dir.x
		rotations[&"head"] = (rotations[&"head"] as Quaternion) * Quaternion(Vector3.RIGHT, 0.4 * jolt)
	if _display > 0.0:
		# Displaying: the jaw opens wide in a call, the head is thrown up,
		# the fore legs lift off the ground.
		var call := _display * (0.6 + 0.4 * absf(sin(_time * 5.0)))
		rotations[&"jaw"] = (rotations[&"jaw"] as Quaternion).slerp(Quaternion(Vector3.RIGHT, -0.7), call)
		rotations[&"head"] = (rotations[&"head"] as Quaternion) * Quaternion(Vector3.RIGHT, 0.35 * _display)
		for leg: StringName in [&"fl", &"fr"]:
			var upper := StringName("leg_%s_upper" % leg)
			var lower := StringName("leg_%s_lower" % leg)
			rotations[upper] = (rotations.get(upper, Quaternion.IDENTITY) as Quaternion).slerp(Quaternion(Vector3.RIGHT, 0.9), _display)
			rotations[lower] = (rotations.get(lower, Quaternion.IDENTITY) as Quaternion).slerp(Quaternion(Vector3.RIGHT, 1.1), _display)


## Tail sweep (`w`: AttackPose weights): cocked, the hips and tail swing to
## one side with the front turned the other way and the head looking back
## along it; then the tail whips across to the other side, the tip furthest.
func _tail_strike(w: Vector2) -> void:
	if w == Vector2.ZERO:
		return
	var side := tail_side
	var swing := side * AttackPose.mix(AttackPose.TAIL_SWING, w)
	for i in DragonRig.TAIL_BONES:
		var bone := StringName("tail%d" % (i + 1))
		var along := float(i + 1) / DragonRig.TAIL_BONES
		rotations[bone] = Quaternion(Vector3.UP, swing * along) * (rotations.get(bone, Quaternion.IDENTITY) as Quaternion)
	# + yaw turns the tail end of the hips right (and its front left).
	rotations[&"hips"] = Quaternion(Vector3.UP, side * AttackPose.mix(AttackPose.TAIL_HIPS, w)) \
			* (rotations.get(&"hips", Quaternion.IDENTITY) as Quaternion)
	rotations[&"chest"] = (rotations.get(&"chest", Quaternion.IDENTITY) as Quaternion) \
			* Quaternion(Vector3.UP, side * AttackPose.mix(AttackPose.TAIL_CHEST, w))
	# The head turns to look back over the shoulder on the tail's side
	# (+ yaw is left for the head, which faces -Z).
	rotations[&"head"] = (rotations.get(&"head", Quaternion.IDENTITY) as Quaternion) \
			* Quaternion(Vector3.UP, -side * AttackPose.mix(AttackPose.TAIL_HEAD, w))
	body_roll += side * AttackPose.mix(AttackPose.TAIL_ROLL, w)


## Straight into the dead pose, no blending (a dead dragon's corpse).
func pose_dead_now() -> void:
	dead = true
	_dead = 1.0
	_fold = 1.0
	_flap = 0.0
	_gait = 0.0
	_air = 0.0
	_swim = 0.0
	update(0.0)


## Dead: rolled onto the left side, lowered to the ground, legs stiff and
## sticking out, neck and tail lying flat. Blended in by `_dead`.
func _lie_dead() -> void:
	var f := smoothstep(0.0, 1.0, _dead)
	body_roll = lerpf(body_roll, DEAD_ROLL, f)
	body_pitch = lerpf(body_pitch, 0.0, f)
	# The pivot sits at hip height: lying on its side, the body's centre is
	# about one body radius above the ground.
	body_bob = lerpf(body_bob, -(_def.leg_length - _def.body_radius * 1.1), f)
	for leg: StringName in DragonRig.LEGS:
		var front := leg == &"fl" or leg == &"fr"
		for part: String in ["upper", "lower", "foot"]:
			var bone := StringName("leg_%s_%s" % [leg, part])
			var limp := Quaternion(Vector3.RIGHT, (0.35 if front else -0.25) if part == "upper" else 0.15)
			rotations[bone] = (rotations[bone] as Quaternion).slerp(limp, f)
	for i in DragonRig.NECK_BONES:
		var bone := StringName("neck%d" % (i + 1))
		rotations[bone] = (rotations[bone] as Quaternion).slerp(Quaternion(Vector3.RIGHT, -0.12), f)
	rotations[&"head"] = (rotations[&"head"] as Quaternion).slerp(Quaternion(Vector3.UP, 0.2), f)
	for i in DragonRig.TAIL_BONES:
		var bone := StringName("tail%d" % (i + 1))
		rotations[bone] = (rotations[bone] as Quaternion).slerp(Quaternion(Vector3.UP, -0.08), f)


func _legs() -> void:
	var stride := _walk_phase / TAU
	var duty := DragonGait.duty(_run)
	var reach := lerpf(LEG_REACH_WALK, LEG_REACH_RUN, _run)
	var fold := lerpf(LEG_FOLD_WALK, LEG_FOLD_RUN, _run)
	# Walking: how far a planted foot travels fore and aft of its rest spot
	# while the body passes over it.
	var step := 0.0
	if _run < 1.0 and speed > 0.01:
		step = minf(duty * DragonGait.stride_length(speed, _def.leg_length, _run) * 0.5, WALK_REACH * _def.leg_length)
	# Crawling: the way it moves over the surface and how far a foot travels.
	var crawl := climb_move.length()
	var crawl_dir := climb_move / crawl if crawl > 0.05 else Vector2.ZERO
	var crawl_step := _crawl_stride().y * _gait
	for leg: StringName in DragonRig.LEGS:
		var front := leg == &"fl" or leg == &"fr"
		var t := DragonGait.leg_phase(stride, leg, _run)
		# Walking: the foot's path, reached by bending the leg.
		var walk := _walk_leg(leg, t, duty, step) if _run < 1.0 else Vector3.ZERO
		# Galloping: the leg swings from the hip; the planted foot sweeps back
		# at an even pace, then the leg lifts, folds and reaches forward.
		var swing := 0.0
		var lift := 0.0
		if t < duty:
			swing = reach * (1.0 - 2.0 * t / duty)
		else:
			var s := (t - duty) / (1.0 - duty)
			swing = reach * (-1.0 + 2.0 * smoothstep(0.0, 1.0, s))
			lift = sin(s * PI) * fold
		swing *= _gait
		lift *= _gait
		var upper := lerpf(walk.x, swing + lift * (0.25 if front else 0.3), _run)
		var lower := lerpf(walk.y, lift * (0.7 if front else -0.75), _run)
		# Toes: rolled or curled (walking), else flat on the ground.
		var toes := walk.z * (1.0 - _run)
		if _swim > 0.0:
			# Paddling: an even stroke, diagonal pairs together.
			var phase := _walk_phase + (0.0 if leg == &"fl" or leg == &"hr" else PI)
			var paddle := maxf(cos(phase), 0.0) * _gait
			upper = lerpf(upper, sin(phase) * 0.5 * _gait + paddle * (0.25 if front else 0.3), _swim)
			lower = lerpf(lower, paddle * (0.7 if front else -0.75), _swim)
			toes *= 1.0 - _swim
		# In the air the legs trail, folded against the belly.
		upper = lerpf(upper, -0.75 if front else -0.9, _air)
		lower = lerpf(lower, 1.5 if front else -0.35, _air)
		# Climbing: the feet on the surface, the legs turned out.
		var out := 0.0
		if _cling > 0.0:
			var c := _climb_leg(leg, ClimbPose.leg_phase(stride, leg), crawl_dir, crawl_step)
			upper = lerpf(upper, c.x, _cling)
			lower = lerpf(lower, c.y, _cling)
			toes = lerpf(toes, c.z, _cling)
			out = c.w * _cling
		if front:
			# The fore legs hang from the chest: undo its bend so they still
			# swing about the vertical.
			upper -= _spine
		if front and _dig > 0.0:
			# Digging: the front claws reach forward and rake back in turn.
			var rake := sin(_time * DIG_RATE * TAU + (0.0 if leg == &"fl" else PI))
			upper = lerpf(upper, 0.75 + 0.45 * rake, _dig)
			lower = lerpf(lower, 0.5 - 0.5 * rake, _dig)
			toes *= 1.0 - _dig
		var foot := (toes - (upper + lower + (_spine if front else 0.0))) * (1.0 - _air) + 0.5 * _air
		rotations[StringName("leg_%s_upper" % leg)] = Quaternion(Vector3.BACK, out) * Quaternion(Vector3.RIGHT, upper)
		rotations[StringName("leg_%s_lower" % leg)] = Quaternion(Vector3.RIGHT, lower)
		rotations[StringName("leg_%s_foot" % leg)] = Quaternion(Vector3.RIGHT, foot)


## A walking leg at its own phase `t`: the ankle's target on the ground (or
## on its arc forward in the swing), reached by bending the leg (two-bone
## IK in the leg's plane). Returns Vector3(upper, lower, toes): the two
## bones' rotations and the foot's angle from flat (- = toes down).
func _walk_leg(leg: StringName, t: float, duty: float, step: float) -> Vector3:
	var rest: Array = _leg_rest[leg]
	var ankle: Vector2 = rest[2]
	var toe: Vector2 = rest[3]
	var front := leg == &"fl" or leg == &"fr"
	var k := 0 if front else 1
	# The ground moves with the body's bob (x is height, y is along the body,
	# + toward the tail).
	var target := ankle - Vector2(body_bob, 0.0)
	var toes := 0.0
	if t < duty:
		# Planted: the foot stays put while the body passes over it (forward
		# of the rest spot to behind it), then rolls onto its toes.
		var s := t / duty
		target.y += step * (2.0 * s - 1.0)
		toes = -WALK_ROLL * smoothstep(0.7, 1.0, s) * _gait
		# Rolling onto the toes lifts the ankle round the planted toe.
		var heel := ankle - toe
		target += heel.rotated(toes) - heel
	else:
		# Swinging forward: lifted, toes curled under.
		var s := (t - duty) / (1.0 - duty)
		target.y += step * (1.0 - 2.0 * smoothstep(0.0, 1.0, s))
		var arc := sin(s * PI) * _gait
		target.x += WALK_LIFT[k] * _def.leg_length * arc
		toes = -WALK_CURL[k] * arc
	var ik := _ik(leg, target)
	return Vector3(ik.x, ik.y, toes)


## A climbing leg at its own phase `t` of the crawl (ClimbPose): turned out
## from the body, the ankle aimed so the foot lies on the surface, sliding
## over it against the way the body moves `dir` while planted and lifting
## clear to reach ahead again. Returns Vector4(upper, lower, toes, out): the
## two bones' rotations about +X, the foot's angle and the turn out (+Z).
func _climb_leg(leg: StringName, t: float, dir: Vector2, step: float) -> Vector4:
	var rest: Array = _leg_rest[leg]
	var top: Vector2 = rest[0]
	var ankle: Vector2 = rest[2]
	var side := 1.0 if leg == &"fr" or leg == &"hr" else -1.0
	var lifted := ClimbPose.lift(t) * _gait
	var off := ClimbPose.foot_offset(dir, step, t)
	var raise := _climb_raise() - _foot_depth(leg) + ClimbPose.LIFT * _def.leg_length * lifted
	# Across the surface the foot goes by turning the leg further out or in:
	# the angle that puts the planted foot that far across, on the surface
	# under the leg's top (a lifted foot keeps the same line).
	var out := ClimbPose.turn_out(side, _climb_height(leg), off.x)
	var target := Vector2(ClimbPose.ankle_height(top.x, ankle.x, raise, absf(out)), ankle.y - off.y)
	var ik := _ik(leg, target)
	return Vector4(ik.x, ik.y, -0.6 * lifted, out)


## Climbing: how much nearer the legs' tops the surface is than standing
## ground (m).
func _climb_raise() -> float:
	return ClimbPose.raise_of(_def.leg_length, _reach() - ClimbPose.hug(_reach(), _def.body_radius))


## Climbing: how far (m) under a leg's top the surface it holds lies.
func _climb_height(leg: StringName) -> float:
	var rest: Array = _leg_rest[leg]
	return maxf((rest[0] as Vector2).x - (rest[2] as Vector2).x - _climb_raise() + _foot_depth(leg), 0.3)


## Climbing: how much further (m) the surface under this foot lies than the
## flat plane (`climb_feet`).
func _foot_depth(leg: StringName) -> float:
	return float(climb_feet.get(leg, 0.0)) * _cling


## Climbing: Vector2(strides per second, planted step in m) of the crawl
## (ClimbPose.stride), the step across kept within every leg's reach.
func _crawl_stride() -> Vector2:
	var crawl := climb_move.length()
	if crawl <= 0.0 or _leg_rest.is_empty():
		return Vector2.ZERO
	var across := INF
	for leg: StringName in DragonRig.LEGS:
		across = minf(across, ClimbPose.ACROSS * ClimbPose.foot_out(_climb_height(leg)))
	return ClimbPose.stride(crawl, _def.leg_length, climb_move / crawl, across)


## Two-bone IK in the leg's plane: the rotations (about +X) of the upper and
## lower bones that put the ankle at `target` (height, along).
func _ik(leg: StringName, target: Vector2) -> Vector2:
	var rest: Array = _leg_rest[leg]
	var top: Vector2 = rest[0]
	var knee: Vector2 = rest[1]
	var ankle: Vector2 = rest[2]
	var upper0 := knee - top
	var lower0 := ankle - knee
	var a := upper0.length()
	var b := lower0.length()
	var to := target - top
	var d := clampf(to.length(), absf(a - b) + 0.001, a + b - 0.001)
	var bend := acos(clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0))
	# The knee bends the way it does at rest (fore elbows back, hind knees
	# forward).
	var side := signf(wrapf(_angle(upper0) - _angle(ankle - top), -PI, PI))
	var upper := wrapf(_angle(to) + side * bend - _angle(upper0), -PI, PI)
	var new_knee := top + upper0.rotated(upper)
	var lower := wrapf(_angle(target - new_knee) - _angle(lower0) - upper, -PI, PI)
	return Vector2(upper, lower)


## The angle of a leg-plane vector (height, along) as a rotation about +X.
static func _angle(v: Vector2) -> float:
	return atan2(v.y, v.x)


func _wings() -> void:
	var beat := 0.8 * _flap
	# Spread: a slight upward V when gliding; flapping bends the wing in a wave
	# from shoulder to tip.
	var arm_up := 0.1 + beat * sin(_flap_phase) + sin(_time * 0.9) * 0.02
	# Displaying: spread and raised high, with a slow shiver.
	arm_up = lerpf(arm_up, DISPLAY_WING_UP + sin(_time * 9.0) * 0.05, _display)
	var fore_up := beat * 0.55 * sin(_flap_phase - 0.8)
	var hand_up := beat * 0.6 * sin(_flap_phase - 1.6)
	# Wing gust: raised high over the back, then one big downstroke.
	var gw := AttackPose.weights(AttackPose.Kind.GUST, _gust_t) if _dead <= 0.0 else Vector2.ZERO
	var g := minf(gw.x + gw.y, 1.0)
	if g > 0.0:
		arm_up = arm_up * (1.0 - g) + AttackPose.mix(AttackPose.GUST_ARM, gw)
		fore_up = fore_up * (1.0 - g) + AttackPose.mix(AttackPose.GUST_FORE, gw)
		hand_up = hand_up * (1.0 - g) + AttackPose.mix(AttackPose.GUST_HAND, gw)
	# Folded (WingFold), as a big bird folds: a flat Z along the flank, the
	# arm back, the forearm forward, the hand back over the lower back, the
	# membrane pleated under the bones. Tucked in a stoop: most of the way.
	# The joints open in turn (shoulder, elbow, finger) and close the other
	# way round, each eased (WingFold.joint_folds).
	_joints = WingFold.joint_folds(maxf(_fold, _tuck * 0.8))
	wing_scale = lerpf(1.0, WingFold.FOLDED_SCALE, _joints.x)
	for side: float in [-1.0, 1.0]:
		var tag := "l" if side < 0.0 else "r"
		var folded: Array = _folded[tag]
		var spread := [_wing_rotation(side, arm_up, 0.0, 0.0), _wing_rotation(side, fore_up, 0.0, 0.0), _wing_rotation(side, hand_up, 0.0, 0.0)]
		var bones := ["arm", "fore", "hand"]
		for i in 3:
			rotations[StringName("wing_%s_%s" % [tag, bones[i]])] = WingFold.blend(spread[i], _half[tag][i], folded[i], _joints[i], _split[tag][i])
	# The membrane fans out last and pleats first, with the hand.
	for bone: StringName in _pleats:
		positions[bone] = (_pleats[bone][0] as Vector3).lerp(_pleats[bone][1], _joints.z)


## Raise a wing bone by `up`, sweep it toward the tail by `back`, and turn its
## trailing edge down by `twist`.
static func _wing_rotation(side: float, up: float, back: float, twist: float) -> Quaternion:
	return Quaternion(Vector3.UP, -side * back) * Quaternion(Vector3.BACK, side * up) * Quaternion(Vector3.RIGHT, twist)


func _tail(delta: float) -> void:
	# The tail lags behind in a turn.
	_tail_swing = lerpf(_tail_swing, clampf(-turn_rate * 0.22, -0.45, 0.45), 1.0 - exp(-delta * 4.0))
	# Galloping, the tail sways less and rises and falls with the back.
	var sway := 0.04 + 0.06 * _gait * (1.0 - 0.6 * _run) + 0.14 * _swim
	var sway_phase := _time * 1.3 if _gait < 0.05 else _walk_phase
	var bound := _run * _gait * (1.0 - _air - _swim)
	# Climbing: the tail hangs along the surface (or off a roof) under its
	# weight, and swings with the spine's wave.
	var hang: Array[float] = []
	var curl := 0.0
	if _cling > 0.0:
		var g := ClimbPose.gravity_in(Basis(_climb_q))
		hang = ClimbPose.tail_pitches(DragonRig.TAIL_ANGLES, ClimbPose.tail_hang_of(g), _cling)
		# Heading across a wall, it curls down toward the ground.
		curl = ClimbPose.tail_side_of(g) * ClimbPose.TAIL_HANG * _cling / DragonRig.TAIL_BONES
	sway += 0.08 * _gait * _cling
	for i in DragonRig.TAIL_BONES:
		var yaw := _tail_swing * (0.5 + 0.15 * i) + sin(sway_phase - i * 0.8) * sway - (_wave if i == 0 else 0.0) + curl
		# Lift the drooping tail level in flight.
		var pitch := -0.13 * _air * (1.0 if i < 3 else 0.3) + sin(_time * 1.9 - i * 0.9) * 0.03 * _air
		pitch += 0.04 * bound * cos(_walk_phase - 0.6 - i * 0.7)
		if not hang.is_empty():
			pitch += hang[i]
		rotations[StringName("tail%d" % (i + 1))] = Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.RIGHT, pitch)


func _neck(delta: float) -> void:
	var yaw := wrapf(look_yaw, -PI, PI)
	var pitch := look_pitch
	if absf(yaw) > LOOK_GIVE_UP:
		yaw = 0.0
		pitch = 0.0
	# The look comes in the body's own frame (`look_in`), so the head turns
	# toward the aim however the body lies; climbing, a little off the
	# surface.
	pitch += ClimbPose.HEAD_UP * _cling
	# Resting, the head lowers onto the surface; asleep, it tucks in and
	# stops following the look.
	pitch -= ClimbPose.REST_HEAD * _rest
	yaw = lerpf(yaw, 0.0, _sleep)
	pitch = lerpf(pitch, ClimbPose.SLEEP_HEAD, _sleep)
	var blend := 1.0 - exp(-delta * 9.0) if delta > 0.0 else 1.0
	_head_yaw = lerpf(_head_yaw, clampf(yaw, -LOOK_YAW_MAX, LOOK_YAW_MAX), blend)
	_head_pitch = lerpf(_head_pitch, clampf(pitch, -LOOK_PITCH_DOWN, LOOK_PITCH_MAX), blend)
	var breathe := sin(_time * 1.2) * 0.015
	# Eating: the head goes down to the ground and bobs (overrides looking).
	var eat_pitch := -1.25 + sin(_time * 7.0) * 0.12
	var pitch_now := lerpf(_head_pitch, eat_pitch, _eat)
	var yaw_now := _head_yaw * (1.0 - _eat)
	# In flight the raised neck stretches forward.
	var stretch := [-0.45, -0.35, 0.0]
	var head_share := 1.0
	for i in DragonRig.NECK_BONES:
		var share: float = NECK_SHARE[i]
		head_share -= share
		# The first neck bone takes out the chest's swing, so the head stays on line.
		rotations[StringName("neck%d" % (i + 1))] = Quaternion(Vector3.UP, yaw_now * share - (_shoulder if i == 0 else 0.0)) \
				* Quaternion(Vector3.RIGHT, pitch_now * share + stretch[i] * _air + breathe + _nod(i) - (_spine + _rock * HEAD_STEADY if i == 0 else 0.0))
	rotations[&"head"] = Quaternion(Vector3.UP, yaw_now * head_share) \
			* Quaternion(Vector3.RIGHT, pitch_now * head_share + 0.9 * _air + _nod(DragonRig.NECK_BONES))
	# Against a wall the neck pulls in, so the snout stays out of the rock.
	var keep := HeadClearance.neck_scale(head_pull)
	for bone: StringName in _neck_rest:
		positions[bone] = (_neck_rest[bone] as Vector3) * keep


## Bone `i`'s share of the head's nod (neck1..3, then the head): in step
## with the fore feet landing, more at a gallop, none standing, flying,
## swimming or eating.
func _nod(i: int) -> float:
	var amount := _gait * (1.0 - _air - _swim) * (1.0 - _eat) * (1.0 - _dead) * (1.0 - _cling)
	if amount <= 0.0:
		return 0.0
	var stride := _walk_phase / TAU - NOD_LAG * i
	# Walking: a dip as each fore foot lands (fl, then fr half a stride on).
	var walk := -cos(TAU * 2.0 * (stride - DragonGait.offset(&"fl", 0.0)))
	# Galloping: one dip as the pair of fore feet comes down.
	var fore := (DragonGait.offset(&"fr", 1.0) + DragonGait.offset(&"fl", 1.0)) * 0.5
	var run := -cos(TAU * (stride - fore))
	var nod := lerpf(NOD_WALK * walk, NOD_RUN * run, _run)
	return nod * float(NOD_SHARE[i]) * amount

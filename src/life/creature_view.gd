class_name CreatureView
extends Node3D
## How one animal looks on screen: its meshes, shown between the last two
## states received (DELAY behind), with legs (or tail) swinging with its
## speed. Dead, held or carried animals lie on their side.

## Seconds behind the newest state, so there is a newer one to move toward.
const DELAY := 0.12
## A rider leans forward fully at this speed (m/s; a horse's gallop).
const RIDE_GALLOP := 12.0

var def: FaunaDef
var creature_scale := 1.0
## Where something held in a mouth hangs (set by FaunaLayer for held ones).
var held_point := Vector3.INF
## The dragon holding it (set by FaunaLayer): drawn in that dragon's jaws,
## turning with its head, instead of at `held_point`.
var holder: Dragon
## Drawn as part of a body that places it (a human player's HumanBody):
## the states only pose it; it keeps its own position and turn.
var attached := false
## A human player's pose (HumanBody): where in the attack to hold it
## (≥ 0: a bow drawn this far; < 0: the attack runs on its clock), and
## the guard up (blocking).
var hold_attack := -1.0
var guard := false
## Last two states and when they arrived (s, local clock).
var _s0: CreatureState
var _s1: CreatureState
var _t0 := 0.0
var _t1 := 0.0
var _body: Node3D
var _legs: Array[Node3D] = []
## Birds: [left, right] wing pivots (they flap while it runs).
var _wings: Array[Node3D] = []
## Bipeds: [left, right] arm pivots, where the shoulders are, and the swing.
var _arms: Array[Node3D] = []
## Humans with a bow: it hangs from the right hand, kept upright.
var _bow: Node3D
## Knights: the right arm with the lance (riding) and with the sword (on foot).
var _arm_mounted: MeshInstance3D
var _arm_foot: MeshInstance3D
## Catapults: the throwing arm's pivot and its angle now.
var _arm: Node3D
var _arm_angle := SiegeBrain.ARM_REST
var _shoulders: Array[Vector3] = []
var _attack_t := 0.0
## Struck (ImpactFx): the push's direction (world, away from the blow), how
## hard (0..1) and how long ago (s).
var _flinch_dir := Vector3.ZERO
var _flinch := 0.0
var _flinch_age := INF
var _tail: Node3D
## Height of the torso's middle: the body turns about it (lying down).
var _centre_y := 0.0
var _phase := 0.0
var _pitch := 0.0
var _side := 0.0
var _parts: Array[MeshInstance3D] = []
var _tint := 0
## Big cats (CatPose): knee pivots (one per leg), the tail's base and tip
## pivots, the hips' height, the stride (0..1), and the body's height over
## the ground the last frame and its smoothed climb rate (m/s, + = up).
var _knees: Array[Node3D] = []
var _cat_tail: Node3D
var _cat_tip: Node3D
var _hip_height := 0.0
var _stride := 0.0
var _climb_rate := 0.0
var _last_y := NAN


func _init(p_def: FaunaDef = null, p_scale: float = 1.0) -> void:
	def = p_def
	creature_scale = p_scale


func _ready() -> void:
	# After the dragons are posed, so a held animal follows this frame's jaw.
	process_priority = 10
	var meshes := CreatureMeshBuilder.build(def)
	var material := FaunaLayer.shared_material()
	if def.body == FaunaDef.BIPED:
		_centre_y = def.leg_length
	elif def.body == FaunaDef.CATAPULT:
		_centre_y = 0.0
	elif def.body != FaunaDef.FISH_BODY:
		_centre_y = def.leg_length + maxf(def.height - def.leg_length, 0.2) * 0.5
	_body = Node3D.new()
	_body.name = "Body"
	_body.position.y = _centre_y
	add_child(_body)
	var mi := MeshInstance3D.new()
	mi.position.y = -_centre_y
	mi.mesh = meshes["body"]
	mi.material_override = material
	_body.add_child(mi)
	if meshes.has("hips"):
		if meshes.has("leg_upper"):
			_cat_parts(meshes, material)
		for hip: Vector3 in ([] if meshes.has("leg_upper") else meshes["hips"]):
			var pivot := Node3D.new()
			pivot.position = hip - Vector3(0.0, _centre_y, 0.0)
			var leg := MeshInstance3D.new()
			leg.mesh = meshes["leg"]
			leg.material_override = material
			leg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pivot.add_child(leg)
			_body.add_child(pivot)
			_legs.append(pivot)
		if meshes.has("wings"):
			for i in 2:
				var pivot := Node3D.new()
				pivot.position = (meshes["wing_at"][i] as Vector3) - Vector3(0.0, _centre_y, 0.0)
				var wing := MeshInstance3D.new()
				wing.mesh = meshes["wings"][i]
				wing.material_override = material
				pivot.add_child(wing)
				_body.add_child(pivot)
				_wings.append(pivot)
		if meshes.has("shoulders"):
			for i in 2:
				var pivot := Node3D.new()
				_shoulders.append((meshes["shoulders"][i] as Vector3) - Vector3(0.0, _centre_y, 0.0))
				pivot.position = _shoulders[i]
				var arm := MeshInstance3D.new()
				arm.mesh = meshes["arm_l" if i == 0 else "arm_r"]
				arm.material_override = material
				pivot.add_child(arm)
				if i == 1 and meshes.has("arm_r_foot"):
					# The lance arm while riding, the sword arm on foot.
					_arm_mounted = arm
					_arm_foot = MeshInstance3D.new()
					_arm_foot.mesh = meshes["arm_r_foot"]
					_arm_foot.material_override = material
					_arm_foot.visible = false
					pivot.add_child(_arm_foot)
				_body.add_child(pivot)
				_arms.append(pivot)
			if meshes.has("bow"):
				var bow := MeshInstance3D.new()
				bow.mesh = meshes["bow"]
				bow.material_override = material
				bow.position = meshes["hand"]
				_arms[1].add_child(bow)
				_bow = bow
	elif meshes.has("arm"):
		_arm = Node3D.new()
		_arm.position = meshes["axle"]
		var arm := MeshInstance3D.new()
		arm.mesh = meshes["arm"]
		arm.material_override = material
		_arm.add_child(arm)
		_arm.rotation.x = _arm_angle
		_body.add_child(_arm)
	else:
		_tail = Node3D.new()
		_tail.position = meshes["tail_at"]
		var tail := MeshInstance3D.new()
		tail.mesh = meshes["tail"]
		tail.material_override = material
		_tail.add_child(tail)
		_body.add_child(_tail)
	scale = Vector3.ONE * creature_scale
	for n in find_children("*", "MeshInstance3D", true, false):
		_parts.append(n as MeshInstance3D)


## A big cat's jointed legs (upper part from the hip, lower from the knee)
## and two-part tail (CreatureMeshBuilder._cat_limbs).
func _cat_parts(meshes: Dictionary, material: Material) -> void:
	for hip: Vector3 in meshes["hips"]:
		var pivot := Node3D.new()
		pivot.position = hip - Vector3(0.0, _centre_y, 0.0)
		var upper := MeshInstance3D.new()
		upper.mesh = meshes["leg_upper"]
		upper.material_override = material
		upper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(upper)
		var knee := Node3D.new()
		knee.position = meshes["knee"]
		var lower := MeshInstance3D.new()
		lower.mesh = meshes["leg_lower"]
		lower.material_override = material
		lower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		knee.add_child(lower)
		pivot.add_child(knee)
		_body.add_child(pivot)
		_legs.append(pivot)
		_knees.append(knee)
		_hip_height = hip.y
	_cat_tail = Node3D.new()
	_cat_tail.position = (meshes["tail_root"] as Vector3) - Vector3(0.0, _centre_y, 0.0)
	var base := MeshInstance3D.new()
	base.mesh = meshes["tail_base"]
	base.material_override = material
	_cat_tail.add_child(base)
	_cat_tip = Node3D.new()
	_cat_tip.position = meshes["tail_joint"]
	var tip := MeshInstance3D.new()
	tip.mesh = meshes["tail_tip"]
	tip.material_override = material
	_cat_tip.add_child(tip)
	_cat_tail.add_child(_cat_tip)
	_body.add_child(_cat_tail)


func push(s: CreatureState, now: float) -> void:
	if _s1 == null:
		_s0 = s
		_t0 = now - 0.1
	else:
		_s0 = _s1
		_t0 = _t1
	_s1 = s
	_t1 = now
	if _s0 == s and not attached:
		position = s.position


func latest() -> CreatureState:
	return _s1


## Dead or held in a mouth (not something to hunt).
func lying() -> bool:
	return _s1 != null and (_s1.state == Creature.State.HELD or _s1.health <= 0.0)


## Knocked down by a wing gust: drawn lying until it gets up.
func knocked_down() -> bool:
	return _s1 != null and (_s1.effects & StatusEffects.DOWN) != 0


## Draws `m` over every part (the hunt sense's glow; null = none).
## Struck by a melee blow: a jolt toward `away` (world, flat), easing out
## (docs/design/attack_anims.md). Looks only.
func flinch(away: Vector3, amount: float) -> void:
	_flinch_dir = Vector3(away.x, 0.0, away.z).normalized()
	_flinch = clampf(amount, 0.0, 1.0)
	_flinch_age = 0.0


## How far into its flinch it is shoved now (0..1).
func flinch_now() -> float:
	return _flinch * ImpactRules.jolt(_flinch_age, ImpactRules.FLINCH_SECONDS)


func set_overlay(m: Material) -> void:
	for part in _parts:
		part.material_overlay = m


func _process(delta: float) -> void:
	var t := Time.get_ticks_usec()
	_do_process(delta)
	PerfStats.since(&"animal_views", t)


func _do_process(delta: float) -> void:
	if _s1 == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var t := clampf((now - DELAY - _t0) / maxf(_t1 - _t0, 0.001), 0.0, 1.0)
	var lying := _s1.state == Creature.State.HELD or _s1.health <= 0.0 or knocked_down()
	if _s1.effects & StatusEffects.TINT != _tint:
		_tint = _s1.effects & StatusEffects.TINT
		var m := FaunaLayer.tinted_material(_tint)
		for part in _parts:
			part.material_override = m
	if attached:
		pass
	elif holder != null and is_instance_valid(holder):
		# Across the jaws by the middle of its body (lying on its side).
		var held := holder.carry_transform()
		var b := held.basis.orthonormalized() * Basis(Vector3.UP, PI * 0.5) * Basis.from_scale(Vector3.ONE * creature_scale)
		global_transform = Transform3D(b, held.origin - b * Vector3(0.0, CreatureMeshBuilder.half_width(def), 0.0))
	elif held_point != Vector3.INF:
		position = held_point
	else:
		position = _s0.position.lerp(_s1.position, t)
	if not attached and (holder == null or not is_instance_valid(holder)):
		# The whole frame, not just the turn: a jaw's tilt from being held
		# must not stay on after it is let go.
		basis = Basis(Vector3.UP, lerp_angle(_s0.yaw, _s1.yaw, t)) * Basis.from_scale(Vector3.ONE * creature_scale)
		_flinch_age += delta
		var jolt := flinch_now()
		if jolt > 0.0 and _flinch_dir != Vector3.ZERO:
			# Shoved away from the blow and tipped over away from it.
			position += _flinch_dir * ImpactRules.FLINCH_SHOVE * jolt * creature_scale * maxf(def.length, 0.5)
			basis = Basis(Vector3.UP.cross(_flinch_dir).normalized(), ImpactRules.FLINCH_TURN * jolt) * basis
	var speed := lerpf(_s0.speed, _s1.speed, t)
	if def.body == FaunaDef.BIPED:
		_biped(delta, speed, lying)
		return
	if def.body == FaunaDef.CATAPULT:
		_catapult(delta)
		return
	if not _knees.is_empty():
		_cat(delta, speed, lying)
		return
	# Legs: diagonal pairs swing together; stride about two leg lengths.
	var stride := maxf(def.leg_length * 2.2 * creature_scale, 0.2)
	_phase = fmod(_phase + speed / stride * PI * delta, TAU)
	var amount := clampf(speed / maxf(def.walk_speed, 0.1), 0.0, 1.0) * (0.75 if speed > def.walk_speed * 1.5 else 0.45)
	for i in _legs.size():
		var sign := 1.0 if i == 0 or i == 3 else -1.0
		_legs[i].rotation.x = sin(_phase) * amount * sign
	if not _wings.is_empty():
		# Running (or held) it flaps; walking the wings lie folded.
		var flap := 0.0
		if speed > def.walk_speed * 1.5 or _s1.state == Creature.State.FLEE or _s1.state == Creature.State.HELD:
			flap = 0.55 + sin(Time.get_ticks_msec() / 1000.0 * 28.0) * 0.55
		for i in _wings.size():
			_wings[i].rotation.z = flap * (-1.0 if i == 0 else 1.0)
	if _tail != null:
		_tail.rotation.y = sin(Time.get_ticks_msec() / 1000.0 * (4.0 + speed * 2.0)) * 0.5
	var want_pitch := 0.0
	match _s1.state:
		Creature.State.GRAZE, Creature.State.EAT:
			want_pitch = -0.18
		Creature.State.ATTACK:
			want_pitch = -0.1 + sin(Time.get_ticks_msec() / 90.0) * 0.08
	_pitch = lerpf(_pitch, want_pitch, 1.0 - exp(-delta * 6.0))
	_side = lerpf(_side, 1.0 if lying else 0.0, 1.0 - exp(-delta * 8.0))
	_body.rotation = Vector3(_pitch, 0.0, _side * PI * 0.5)
	_body.position.y = lerpf(_centre_y, CreatureMeshBuilder.half_width(def) if _centre_y > 0.0 else 0.0, _side)


## Big cats: legs, back and tail from CatPose. Going up or down a tree
## (it rises or sinks faster than it moves along) the body tips along the
## trunk, head first, and the legs keep climbing.
func _cat(delta: float, speed: float, lying: bool) -> void:
	var y := position.y
	if not is_nan(_last_y) and delta > 0.0:
		_climb_rate = lerpf(_climb_rate, (y - _last_y) / delta, 1.0 - exp(-delta * 6.0))
	_last_y = y
	var climbing := absf(_climb_rate) > 0.4 and absf(_climb_rate) > speed and not lying
	var pace := absf(_climb_rate) if climbing else speed
	var hip_h := _hip_height * creature_scale
	var run := 0.0 if climbing else DragonGait.run_amount(pace, def.walk_speed * creature_scale, def.run_speed * creature_scale)
	if lying:
		pace = 0.0
	_stride = fposmod(_stride + DragonGait.stride_rate(pace, hip_h, run) * delta, 1.0)
	var pose := CatPose.at(_stride, pace, run, hip_h, Time.get_ticks_msec() / 1000.0)
	for i in _legs.size():
		_legs[i].rotation.x = pose.hip[i]
		_knees[i].rotation.x = pose.knee[i]
	_cat_tail.rotation = Vector3(pose.tail_lift, pose.tail_sway, 0.0)
	_cat_tip.rotation.x = pose.tail_curl
	var want_pitch := pose.pitch
	match _s1.state:
		Creature.State.EAT:
			want_pitch = -0.18
		Creature.State.ATTACK:
			want_pitch = -0.1 + sin(Time.get_ticks_msec() / 90.0) * 0.08
	if climbing:
		want_pitch = 1.25 * signf(_climb_rate)
	_pitch = lerpf(_pitch, want_pitch, 1.0 - exp(-delta * (6.0 if climbing else 12.0)))
	_side = lerpf(_side, 1.0 if lying else 0.0, 1.0 - exp(-delta * 8.0))
	_body.rotation = Vector3(_pitch, 0.0, _side * PI * 0.5 + pose.roll * (1.0 - _side))
	_body.position.y = lerpf(_centre_y + pose.rise / creature_scale, CreatureMeshBuilder.half_width(def), _side)


## Catapults: the arm swings through SiegeBrain's throw cycle while it
## shoots (a new wind-up starts from rest); otherwise it eases to rest.
func _catapult(delta: float) -> void:
	var sd := def as SiegeDef
	var ab := sd.missile_def() if sd != null else null
	if _s1.state == Creature.State.SHOOT and ab != null:
		if _attack_t <= 0.0:
			_attack_t = SiegeBrain.START
		_attack_t = fmod(_attack_t + delta / maxf(ab.cooldown, 0.5), 1.0)
		_arm_angle = SiegeBrain.arm_angle(_attack_t)
	else:
		_attack_t = 0.0
		_arm_angle = move_toward(_arm_angle, SiegeBrain.ARM_REST, delta * 0.6)
	_arm.rotation.x = _arm_angle


## Humans: legs, arms and torso from BipedPose; dead ones lie on their back.
func _biped(delta: float, speed: float, lying: bool) -> void:
	var stride := maxf(def.leg_length * 1.6 * creature_scale, 0.2)
	_phase = fmod(_phase + speed / stride * PI * delta, TAU)
	var h := def as HumanDef
	var shooting := _s1.state == Creature.State.SHOOT and not lying and h != null and h.missile_def() != null
	var attacking := (_s1.state == Creature.State.ATTACK and not lying) or shooting
	var on_horse := _s1.riding
	if attacking:
		var period := h.missile_def().cooldown if shooting else (h.strike_interval(on_horse) if h != null else def.attack_interval)
		_attack_t = fmod(_attack_t + delta / maxf(period, 0.2), 1.0)
		if hold_attack >= 0.0:
			_attack_t = hold_attack
	else:
		_attack_t = 0.0
	var riding := _s1.riding and not lying
	var weapon := h.held_weapon(on_horse) if h != null else &"sword"
	if _arm_foot != null:
		_arm_foot.visible = not on_horse
		_arm_mounted.visible = on_horse
	var pose: BipedPose
	var working := _s1.state == Creature.State.WORK and not lying and not riding
	if working:
		_attack_t = fmod(_attack_t + delta / BipedPose.WORK_STROKE, 1.0)
	if working:
		pose = BipedPose.work(_attack_t)
	elif riding:
		# A lance couched for the charge: galloping at a dragon.
		var couched := weapon == &"lance" and _s1.state == Creature.State.CHASE and speed > BipedPose.COUCH_SPEED
		pose = BipedPose.riding(_phase, speed / RIDE_GALLOP, _attack_t, attacking,
				weapon, h != null and h.shield, shooting, couched)
	else:
		pose = BipedPose.at(_phase, 0.0 if lying else speed, def.walk_speed, _attack_t, attacking,
				weapon, h != null and h.shield, shooting)
	if guard and not lying:
		BipedPose.guard(pose, h != null and h.shield)
	_legs[0].rotation.x = pose.leg_l
	_legs[1].rotation.x = pose.leg_r
	for leg in _legs:
		leg.rotation.z = pose.spread * signf(leg.position.x)
	_arms[0].rotation.x = pose.arm_l
	_arms[1].rotation.x = pose.arm_r
	_arms[1].position.z = _shoulders[1].z - pose.reach_r
	if _bow != null:
		_bow.rotation.x = -pose.arm_r
	_side = lerpf(_side, 1.0 if lying else 0.0, 1.0 - exp(-delta * 8.0))
	_body.rotation = Vector3(pose.lean + _side * PI * 0.5, pose.twist, 0.0)
	# Seated: the hips are at its position (the saddle).
	_body.position.y = 0.0 if riding else lerpf(_centre_y, CreatureMeshBuilder.half_width(def), _side)


## The pose drawn now (tests and scenarios): {"legs": [l, r], "arms": [l, r], "lying": 0..1,
## "riding", "hips": the hips' height over its position}.
func pose_now() -> Dictionary:
	var legs: Array[float] = []
	for l in _legs:
		legs.append(l.rotation.x)
	var arms: Array[float] = []
	for a in _arms:
		arms.append(a.rotation.x)
	return {"legs": legs, "arms": arms, "lying": _side, "riding": _s1 != null and _s1.riding, "hips": _body.position.y if _body != null else 0.0}


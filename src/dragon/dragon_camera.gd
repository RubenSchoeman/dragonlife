class_name DragonCamera
extends Camera3D
## Third-person camera: orbits a point above the target's back. Mouse turns
## it, the zoom actions change the distance, terrain pushes it closer.
## Zoomed in all the way, one more step in goes first person: the camera sits
## on a dragon's head and looks only as far as the head turns
## (FirstPersonRules); zooming out leaves it. The look yaw and pitch mean the
## same in both, so steering, aiming and biting do not change.
## Climbing, the view rolls with the dragon (CameraFrame; upside down on a
## ceiling): yaw and pitch are then kept in the rolled frame, and
## `look_angles` gives the world look to send (docs/design/gecko_climb.md).

const PITCH_MIN := -1.35
const PITCH_MAX := 1.2
## Pitch when the camera sits in its usual place behind and above the target.
const REST_PITCH := -0.3
## Height of the orbit point above an adult dragon's origin (CombatRules.aim_ray
## rebuilds the aim dot's ray from it on the server).
const DRAGON_HEIGHT := 3.0
## Metres the view shakes at most in a storm's strongest gusts.
const SHAKE := 0.35

var target: Node3D
## Radians. Yaw 0 looks along -Z; positive yaw turns left; positive pitch looks up.
var yaw := 0.0
var pitch := REST_PITCH
var distance := 14.0
var min_distance := 6.0
var max_distance := 40.0
## Height of the orbit point above the target's origin.
var height := DRAGON_HEIGHT
var mouse_sensitivity := 0.003
## Asked for by zooming in all the way; shown while the target is a hatched
## dragon (see `is_first_person`).
var first_person := false

var _current_distance := 14.0
## The rolled view frame (level unless the dragon climbs, or easing back).
var frame := CameraFrame.new()
## Shake from melee blows (ImpactRules): 0..1, decaying.
var trauma := 0.0
## The eye sphere for sweeps (HeadClearance.EYE_RADIUS).
var _eye_sphere: SphereShape3D


func _init(p_target: Node3D = null) -> void:
	target = p_target


func _ready() -> void:
	far = 6000.0
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _unhandled_input(event: InputEvent) -> void:
	if not current:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		if is_first_person() and frame.is_level():
			# Turn from what the view shows, no further than the head goes.
			yaw = FirstPersonRules.turned((target as Dragon).motion.yaw, yaw, -motion.relative.x * mouse_sensitivity)
		else:
			yaw = wrapf(yaw - motion.relative.x * mouse_sensitivity, -PI, PI)
		pitch = clampf(pitch - motion.relative.y * mouse_sensitivity, PITCH_MIN, PITCH_MAX)
	elif event.is_action_pressed("zoom_in"):
		if distance <= min_distance and _can_first_person():
			first_person = true
		distance = maxf(distance / 1.15, min_distance)
	elif event.is_action_pressed("zoom_out"):
		if first_person:
			first_person = false
		else:
			distance = minf(distance * 1.15, max_distance)


## True while the camera looks from the dragon's head.
func is_first_person() -> bool:
	return first_person and _can_first_person()


func _can_first_person() -> bool:
	return target is Dragon and not (target as Dragon).is_egg()


func _process(delta: float) -> void:
	if target == null or not current:
		return
	trauma = maxf(trauma - delta * ImpactRules.SHAKE_DECAY, 0.0)
	_keep_head_clear(delta)
	var rolled := frame.step(_view_up(), delta, Vector2(yaw, pitch))
	yaw = wrapf(rolled.x, -PI, PI)
	pitch = clampf(rolled.y, PITCH_MIN, PITCH_MAX)
	if is_first_person():
		_first_person()
		# Less from the head: the view is close.
		global_position += ImpactRules.shake_offset(trauma, Time.get_ticks_msec() / 1000.0) * 0.3
		return
	# A young dragon is small: the camera comes in closer and lower.
	var view_scale := clampf((target as Dragon).size(), 0.2, 1.0) if target is Dragon else 1.0
	var pivot := target.get_global_transform_interpolated().origin + Vector3.UP * height * view_scale
	if not frame.is_level() and target is Dragon:
		# Rolled: over the drawn body's back along the view's up.
		var d := target as Dragon
		var base := target.get_global_transform_interpolated().origin + Vector3.UP * d.def.leg_length
		if d.model != null and d.motion.mode == DragonMode.CLING:
			base += d.global_basis * d.model.animator.body_shift
		pivot = base + frame.up() * (height * view_scale - d.def.leg_length)
	if target is HumanBody:
		# In the saddle: the orbit point rises with the rider.
		pivot += Vector3.UP * (target as HumanBody).camera_lift()
	var basis_now := frame.basis(yaw, pitch)
	var back := basis_now.z
	var dist := distance * view_scale
	# Terrain between the dragon and the camera pulls the camera in at once;
	# it eases back out when the view is clear again.
	var free := dist
	var query := PhysicsRayQueryParameters3D.create(pivot, pivot + back * (dist + 1.0))
	if target is CollisionObject3D:
		query.exclude = [(target as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		free = clampf(pivot.distance_to(hit["position"]) - 1.0, minf(1.5, dist), dist)
	_current_distance = free if free < _current_distance else move_toward(_current_distance, free, delta * 20.0)
	var hit_shake := ImpactRules.shake_offset(trauma, Time.get_ticks_msec() / 1000.0) * view_scale
	global_transform = Transform3D(basis_now, pivot + back * _current_distance + _storm_shake(view_scale) + hit_shake)


## A melee blow landed on or by the dragon seen: shake (ImpactFx).
func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


## A small shake while a storm's wind buffets the dragon in the air
## (docs/design/storms.md). Only the view: the dragon flies as it is pushed.
func _storm_shake(view_scale: float) -> Vector3:
	var d := target as Dragon
	if d == null or d.storm_gust == Vector3.ZERO:
		return Vector3.ZERO
	var amp := clampf(d.storm_gust.length() / 25.0, 0.0, 1.0) * SHAKE * view_scale
	var t := Time.get_ticks_msec() / 1000.0
	return Vector3(sin(t * 13.7) + sin(t * 23.1) * 0.5, sin(t * 17.3 + 1.0) + sin(t * 29.9) * 0.4, sin(t * 11.9 + 2.0)) * amp


## On the head, looking where the dragon looks (level at rest pitch).
func _first_person() -> void:
	var d := target as Dragon
	if not frame.is_level():
		# Rolled with the climbing body: the look kept in its frame.
		var at := d.model.eye_position() if d.model != null \
				else d.get_global_transform_interpolated().origin + frame.up() * height * clampf(d.size(), 0.2, 1.0)
		global_transform = Transform3D(frame.basis(yaw, pitch - REST_PITCH), _clear_eye(d, at))
		_current_distance = min_distance * clampf(d.size(), 0.2, 1.0)
		return
	var backing := d.input.move.y < -0.3
	yaw = FirstPersonRules.look_yaw(d.motion.yaw, yaw, backing)
	var view := FirstPersonRules.view_yaw(d.motion.yaw, yaw)
	# No model drawn (headless): the server's eye stands in (Dragon.aim_ray).
	var eye := d.model.eye_position() if d.model != null \
			else AimRules.eye(d.def, d.get_global_transform_interpolated().origin, view)
	global_transform = Transform3D(Basis.from_euler(Vector3(pitch - REST_PITCH, view, 0.0)), _clear_eye(d, eye))
	# Back out to the closest orbit when leaving.
	_current_distance = min_distance * clampf(d.size(), 0.2, 1.0)


## The point inside the dragon's collision body the eye is swept from: in
## the open, since the body collides with the terrain.
static func body_anchor(d: Dragon) -> Vector3:
	var shape := d.get_node_or_null("Body") as CollisionShape3D
	var local := shape.position if shape != null else Vector3.UP * d.def.leg_length
	return d.get_global_transform_interpolated() * local


## `eye` moved back toward the body until a sphere round it is out of the
## terrain (HeadClearance): the view never looks from inside a wall.
func _clear_eye(d: Dragon, eye: Vector3) -> Vector3:
	var anchor := body_anchor(d)
	var safe := _sweep(anchor, eye, HeadClearance.EYE_RADIUS)
	return HeadClearance.clear_eye(anchor, eye, safe)


## Share of the way from `from` to `to` a sphere of `radius` moves before
## it touches the terrain (1 = clear all the way).
func _sweep(from: Vector3, to: Vector3, radius: float) -> float:
	if not is_inside_tree() or from.is_equal_approx(to):
		return 1.0
	if _eye_sphere == null:
		_eye_sphere = SphereShape3D.new()
	_eye_sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _eye_sphere
	query.transform = Transform3D(Basis.IDENTITY, from)
	query.motion = to - from
	query.collision_mask = 1 << (Dragon.LAYER_TERRAIN - 1)
	var result := get_world_3d().direct_space_state.cast_motion(query)
	return result[0] if result.size() > 0 else 1.0


## The local dragon's neck pulls in while its snout would be in the terrain
## and stretches out once the whole neck is clear (HeadClearance).
func _keep_head_clear(delta: float) -> void:
	var d := target as Dragon
	if d == null or d.model == null or d.is_egg():
		return
	var animator := d.model.animator
	var anchor := body_anchor(d)
	var base := d.model.neck_base()
	var tip := d.model.snout_tip()
	var margin := HeadClearance.MARGIN * clampf(d.size(), 0.2, 1.0)
	var out := (tip - base).normalized() * margin
	var full := HeadClearance.full_tip(base, tip, HeadClearance.neck_scale(animator.head_pull))
	var r := HeadClearance.EYE_RADIUS
	var blocked := _sweep(anchor, tip + out, r) < 1.0
	var clear_full := not blocked and _sweep(anchor, full + out, r) >= 1.0
	animator.head_pull = HeadClearance.step(animator.head_pull, blocked, clear_full, delta)


## Closer and lower, for a human player.
func fit_human() -> void:
	distance = 5.0
	min_distance = 2.0
	max_distance = 14.0
	height = 1.5
	_current_distance = distance


## The view's up target: the held surface's normal while the dragon
## climbs, else the world's up.
func _view_up() -> Vector3:
	var d := target as Dragon
	if d != null and d.motion.mode == DragonMode.CLING and d.motion.climb_normal != Vector3.ZERO:
		return d.motion.climb_normal
	return Vector3.UP


## The look to send (DragonInput.look_yaw, look_pitch): the world angles of
## what the view looks along (the 3rd-person pitch counted from the orbit's
## rest, as before).
func look_angles() -> Vector2:
	if frame.is_level():
		return Vector2(yaw, pitch - REST_PITCH)
	if is_first_person():
		return CameraFrame.angles_of(frame.world_dir(yaw, pitch - REST_PITCH))
	var a := CameraFrame.angles_of(frame.world_dir(yaw, pitch))
	return Vector2(a.x, a.y - REST_PITCH)


## Puts the camera straight behind a target facing `target_yaw`.
func look_from_behind(target_yaw: float) -> void:
	frame = CameraFrame.new()
	yaw = target_yaw
	pitch = REST_PITCH

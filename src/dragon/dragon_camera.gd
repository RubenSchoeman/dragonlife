class_name DragonCamera
extends Camera3D
## Third-person camera: orbits a point above the target's back. Mouse turns
## it, the zoom actions change the distance, terrain pushes it closer.

const PITCH_MIN := -1.35
const PITCH_MAX := 1.2
## Pitch when the camera sits in its usual place behind and above the target.
const REST_PITCH := -0.3
## Height of the orbit point above an adult dragon's origin (CombatRules.aim_ray
## rebuilds the aim dot's ray from it on the server).
const DRAGON_HEIGHT := 3.0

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

var _current_distance := 14.0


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
		yaw = wrapf(yaw - motion.relative.x * mouse_sensitivity, -PI, PI)
		pitch = clampf(pitch - motion.relative.y * mouse_sensitivity, PITCH_MIN, PITCH_MAX)
	elif event.is_action_pressed("zoom_in"):
		distance = maxf(distance / 1.15, min_distance)
	elif event.is_action_pressed("zoom_out"):
		distance = minf(distance * 1.15, max_distance)


func _process(delta: float) -> void:
	if target == null or not current:
		return
	# A young dragon is small: the camera comes in closer and lower.
	var view_scale := clampf((target as Dragon).size(), 0.2, 1.0) if target is Dragon else 1.0
	var pivot := target.get_global_transform_interpolated().origin + Vector3.UP * height * view_scale
	if target is HumanBody:
		# In the saddle: the orbit point rises with the rider.
		pivot += Vector3.UP * (target as HumanBody).camera_lift()
	var basis_now := Basis.from_euler(Vector3(pitch, yaw, 0.0))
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
	global_transform = Transform3D(basis_now, pivot + back * _current_distance)


## Closer and lower, for a human player.
func fit_human() -> void:
	distance = 5.0
	min_distance = 2.0
	max_distance = 14.0
	height = 1.5
	_current_distance = distance


## Puts the camera straight behind a target facing `target_yaw`.
func look_from_behind(target_yaw: float) -> void:
	yaw = target_yaw
	pitch = REST_PITCH

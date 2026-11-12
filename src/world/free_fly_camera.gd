class_name FreeFlyCamera
extends Camera3D
## Free-flying debug camera (F3 or the `freecam` command). Move with the
## movement actions, ascend/descend, and hold sprint to go faster. Only acts
## while it is the current camera.

var speed := 40.0
var sprint_multiplier := 5.0
var mouse_sensitivity := 0.003

var _yaw := 0.0
var _pitch := 0.0


func _ready() -> void:
	far = 6000.0
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_yaw = rotation.y
	_pitch = rotation.x


func _unhandled_input(event: InputEvent) -> void:
	if not current:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		_yaw -= motion.relative.x * mouse_sensitivity
		_pitch = clampf(_pitch - motion.relative.y * mouse_sensitivity, -1.5, 1.5)
		rotation = Vector3(_pitch, _yaw, 0.0)


func _process(delta: float) -> void:
	if not current:
		return
	var move := Vector3(
			Input.get_axis("move_left", "move_right"),
			Input.get_axis("descend", "ascend"),
			Input.get_axis("move_back", "move_forward"))
	if move == Vector3.ZERO:
		return
	var step := speed * delta * (sprint_multiplier if Input.is_action_pressed("sprint") else 1.0)
	var b := global_transform.basis
	position += (b.x * move.x + Vector3.UP * move.y - b.z * move.z) * step


## Points the camera and keeps mouse-look in step (use instead of `look_at`).
func aim_at(target: Vector3) -> void:
	look_at(target)
	sync_look()


## Call after setting the transform directly, so mouse-look carries on from it.
func sync_look() -> void:
	_yaw = rotation.y
	_pitch = rotation.x
	rotation.z = 0.0

class_name PlayerController
extends Node
## Turns the local player's input actions and camera direction into the
## dragon's DragonInput each physics tick. Disable it to drive the dragon from
## a scenario or bot instead.

## How far the camera's aim ray looks for terrain (m).
const AIM_DISTANCE := 200.0

var dragon: Dragon
var camera: DragonCamera
var enabled := true:
	set(value):
		enabled = value
		if dragon != null:
			dragon.input.clear()
			# A scenario or bot drives it now: bots' flight controls (A/D
			# turn, W flies at flap speed), not the player's it had a tick ago.
			dragon.input.player_flight = enabled


func _init(p_dragon: Dragon = null, p_camera: DragonCamera = null) -> void:
	dragon = p_dragon
	camera = p_camera


func _physics_process(_delta: float) -> void:
	if not enabled or dragon == null:
		return
	var input := dragon.input
	input.move = Vector2(
			Input.get_axis("move_left", "move_right"),
			Input.get_axis("move_back", "move_forward"))
	input.sprint = Input.is_action_pressed("sprint")
	input.flap = Input.is_action_pressed("flap")
	input.descend = Input.is_action_pressed("descend")
	input.tuck = Input.is_action_pressed("tuck_wings")
	if camera != null:
		input.look_yaw = camera.yaw
		# The camera rests a little above the dragon looking down; that counts as level.
		input.look_pitch = camera.pitch - DragonCamera.REST_PITCH
		input.player_flight = true
		# A banked turn turns the camera with the dragon.
		camera.yaw = wrapf(camera.yaw + dragon.motion.bank_turn, -PI, PI)
		input.look_yaw = camera.yaw
	dragon.motion.bank_turn = 0.0
	input.dig = Input.is_action_pressed("dig")
	input.eat = Input.is_action_pressed("eat")
	input.ability = Input.is_action_pressed("ability")
	input.nest = Input.is_action_pressed("nest")
	input.display = Input.is_action_pressed("display")
	input.hunt = Input.is_action_pressed("hunt")
	# The click that captures the mouse is not a bite.
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	input.bite = captured and Input.is_action_pressed("bite")
	input.claw = captured and Input.is_action_pressed("claw")
	input.dig_target = _dig_target() if input.dig else Vector3.INF


## The surface point the dragon would dig: toward what the screen centre
## shows, within the dragon's reach.
func _dig_target() -> Vector3:
	if camera == null:
		return Vector3.INF
	var from := camera.global_position
	var aim := from - camera.global_basis.z * AIM_DISTANCE
	var query := PhysicsRayQueryParameters3D.create(from, aim, 1 << (Dragon.LAYER_TERRAIN - 1))
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		aim = hit["position"]
	return dragon.dig_target_toward(aim)

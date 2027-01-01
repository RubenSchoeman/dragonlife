class_name PlayerController
extends Node
## Turns the local player's input actions and camera direction into its
## body's DragonInput (a dragon's or a human's) each physics tick. Disable
## it to drive the body from a scenario or bot instead.

## How far the camera's aim ray looks for terrain (m).
const AIM_DISTANCE := 200.0

var body: PlayerBody
## `body` if it is a dragon (bank turns, digging), else null.
var dragon: Dragon
var camera: DragonCamera
## Its call wheel: a bite pressed while it is open chooses a call instead.
var targeting: Targeting
var _bite_down := false
var _choosing := false
var enabled := true:
	set(value):
		enabled = value
		if body != null:
			body.input.clear()
			# A scenario or bot drives it now: bots' flight controls (A/D
			# turn, W flies at flap speed), not the player's it had a tick ago.
			body.input.player_flight = enabled


func _init(p_body: PlayerBody = null, p_camera: DragonCamera = null) -> void:
	body = p_body
	dragon = p_body as Dragon
	camera = p_camera


func _physics_process(_delta: float) -> void:
	if not enabled or body == null:
		return
	var input := body.input
	input.move = Vector2(
			Input.get_axis("move_left", "move_right"),
			Input.get_axis("move_back", "move_forward"))
	input.sprint = Input.is_action_pressed("sprint")
	input.flap = Input.is_action_pressed("flap")
	input.descend = Input.is_action_pressed("descend")
	input.tuck = Input.is_action_pressed("tuck_wings")
	if camera != null:
		# The camera rests a little above the dragon looking down; that counts
		# as level. Rolled with a climbing dragon, its world look
		# (docs/design/gecko_climb.md).
		var look := camera.look_angles()
		input.look_yaw = look.x
		input.look_pitch = look.y
		input.player_flight = true
		input.first_person = camera.is_first_person()
		if dragon != null and camera.frame.is_level():
			# A banked turn turns the camera with the dragon.
			camera.yaw = wrapf(camera.yaw + dragon.motion.bank_turn, -PI, PI)
			input.look_yaw = camera.yaw
	if dragon != null:
		dragon.motion.bank_turn = 0.0
	input.dig = Input.is_action_pressed("dig")
	input.eat = Input.is_action_pressed("eat")
	input.ability = Input.is_action_pressed("ability")
	input.nest = Input.is_action_pressed("nest")
	input.target = Input.is_action_pressed("target")
	input.call_wheel = Input.is_action_pressed("call_wheel")
	input.hunt = Input.is_action_pressed("hunt")
	input.switch_weapon = Input.is_action_pressed("switch_weapon")
	# The click that captures the mouse is not a bite. A game driven through
	# the test bridge has no mouse to capture (docs/design/test_bridge.md).
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or TestBridge.counts_mouse_captured()
	var bite := captured and Input.is_action_pressed("bite")
	if bite and not _bite_down:
		_choosing = targeting != null and targeting.menu_open
	_bite_down = bite
	input.choose = bite and _choosing
	input.bite = bite and not _choosing
	input.claw = captured and Input.is_action_pressed("claw")
	input.tail = Input.is_action_pressed("tail")
	input.gust = Input.is_action_pressed("gust")
	input.dig_target = _dig_target() if input.dig and dragon != null else Vector3.INF
	if body is HumanBody and camera != null:
		# A human's shots fly from its eyes toward what the screen centre shows.
		input.look_pitch = _aim_pitch(body as HumanBody)


## The look pitch from a human's eyes to the point the screen centre shows
## (terrain within AIM_DISTANCE, else that far along the view).
func _aim_pitch(h: HumanBody) -> float:
	var from := camera.global_position
	var aim := from - camera.global_basis.z * AIM_DISTANCE
	var query := PhysicsRayQueryParameters3D.create(from, aim, 1 << (Dragon.LAYER_TERRAIN - 1))
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and (hit["position"] as Vector3).distance_to(from) > 3.0:
		aim = hit["position"]
	var eye := h.eye()
	var to := aim - eye
	return atan2(to.y, Vector2(to.x, to.z).length())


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

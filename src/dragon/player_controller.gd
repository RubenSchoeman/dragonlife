class_name PlayerController
extends Node
## Turns the local player's input actions and camera direction into the
## dragon's DragonInput each physics tick. Disable it to drive the dragon from
## a scenario or bot instead.

var dragon: Dragon
var camera: DragonCamera
var enabled := true:
	set(value):
		enabled = value
		if dragon != null:
			dragon.input.clear()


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
	if camera != null:
		input.look_yaw = camera.yaw
		# The camera rests a little above the dragon looking down; that counts as level.
		input.look_pitch = camera.pitch - DragonCamera.REST_PITCH

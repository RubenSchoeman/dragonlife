class_name DragonMotion
extends RefCounted
## Movement rules for one dragon: plain class, no nodes. Each physics tick the
## owner calls `step()` with the input and what surrounds the body, moves the
## body by `velocity`, and writes back the velocity that was really achieved.
## The same code will run on the server and for client prediction (Phase 3).
## See docs/design/dragon.md.

var def: DragonDef
var mode: int = DragonMode.GROUND
var velocity := Vector3.ZERO
## Heading, radians. 0 faces -Z; positive turns left.
var yaw := 0.0
## How fast the heading changed in the last step, rad/s (for animation).
var turn_rate := 0.0

var _off_ground_time := 0.0


func _init(p_def: DragonDef = null) -> void:
	def = p_def if p_def != null else DragonDef.new()


## Unit vector the dragon faces.
func forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


## Advances one tick. `on_floor`: the body stands on something.
func step(input: DragonInput, on_floor: bool, delta: float) -> void:
	var old_yaw := yaw
	_step_ground(input, on_floor, delta)
	turn_rate = angle_difference(old_yaw, yaw) / delta if delta > 0.0 else 0.0


func _step_ground(input: DragonInput, on_floor: bool, delta: float) -> void:
	var wanted := input.wanted_direction()
	var target := Vector3.ZERO
	if wanted != Vector3.ZERO:
		var off := _turn_toward(wanted, def.ground_turn_rate, delta)
		var top := def.run_speed if input.sprint else def.walk_speed
		# A dragon walks the way it faces: it slows down to turn round.
		target = forward() * top * wanted.length() * maxf(cos(off), 0.0)
	var horizontal := Vector3(velocity.x, 0.0, velocity.z).move_toward(target, def.ground_accel * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if on_floor:
		velocity.y = 0.0
		_off_ground_time = 0.0
	else:
		velocity.y -= def.gravity * delta
		_off_ground_time += delta


## Turns the heading toward a horizontal direction at up to `rate` rad/s.
## Returns the angle still left to turn (signed).
func _turn_toward(direction: Vector3, rate: float, delta: float) -> float:
	var target_yaw := atan2(-direction.x, -direction.z)
	var diff := angle_difference(yaw, target_yaw)
	var turn := clampf(diff, -rate * delta, rate * delta)
	yaw = wrapf(yaw + turn, -PI, PI)
	return diff - turn

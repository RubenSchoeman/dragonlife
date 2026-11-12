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

## True in a tick where the wings beat (Phase 5 charges stamina for it).
var flapping := false
## Set false to forbid flapping (Phase 5: out of stamina). The dragon can
## then still glide but not take off or climb.
var flap_allowed := true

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
	var wants_flap := input.flap and flap_allowed
	flapping = false
	match mode:
		DragonMode.GROUND:
			if wants_flap and _off_ground_time <= def.fall_grace:
				# Take off: jump, then the air rules take over.
				mode = DragonMode.AIR
				velocity.y = def.takeoff_speed
				_step_air(input, wants_flap, delta)
			else:
				_step_ground(input, on_floor, delta)
		DragonMode.AIR:
			if on_floor and not wants_flap:
				mode = DragonMode.GROUND
				_off_ground_time = 0.0
				_step_ground(input, on_floor, delta)
			else:
				_step_air(input, wants_flap, delta)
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
		# A short drop (a step, a bump) is not worth opening the wings for.
		if _off_ground_time > def.fall_grace:
			mode = DragonMode.AIR


## Simple "arcade" flight: forward speed and vertical speed each go toward a
## target that depends on what is held. See docs/design/dragon.md.
func _step_air(input: DragonInput, wants_flap: bool, delta: float) -> void:
	flapping = wants_flap
	_off_ground_time = def.fall_grace + 1.0
	# In the air `move_back` brakes instead of turning the dragon round.
	var brake := input.move.y < -0.3
	var steer := DragonInput.new()
	steer.look_yaw = input.look_yaw
	steer.move = Vector2(input.move.x, maxf(input.move.y, 0.0))
	var wanted := steer.wanted_direction()
	var speed := horizontal_speed()
	if wanted != Vector3.ZERO:
		# Slow flight (hovering) can turn on the spot; fast flight turns wide.
		var rate := lerpf(def.air_turn_rate * 2.0, def.air_turn_rate, clampf(speed / def.glide_speed, 0.0, 1.0))
		_turn_toward(wanted, rate, delta)

	var target_speed := def.glide_speed
	var target_climb := -def.glide_sink
	var diving := false
	if flapping:
		# No direction held: hover (and take off straight up).
		target_speed = (def.flap_sprint_speed if input.sprint else def.flap_speed) * wanted.length()
		target_climb = -def.flap_climb * 0.5 if input.descend else def.flap_climb
		if brake:
			target_speed = 0.0
	elif input.descend:
		diving = true
		target_speed = def.dive_speed
		target_climb = -def.dive_sink
	elif brake:
		target_speed = def.brake_speed
		target_climb = -def.brake_sink

	if speed < target_speed:
		speed = move_toward(speed, target_speed, def.air_accel * (1.5 if diving else 1.0) * delta)
	else:
		# Extra speed (from a dive) fades slowly unless braking or hovering.
		var slow_down := def.air_accel if brake or (flapping and wanted == Vector3.ZERO) else def.swoop_drag
		speed = move_toward(speed, target_speed, slow_down * delta)

	if not diving:
		# Swoop: speed above gliding speed turns into lift.
		target_climb += maxf(speed - maxf(target_speed, def.glide_speed), 0.0) * def.swoop_lift
	if not flapping and not brake:
		# Stall: too slow to glide, so it drops while it picks up speed.
		var stall_speed := def.glide_speed * 0.6
		target_climb -= clampf(1.0 - speed / stall_speed, 0.0, 1.0) * def.stall_sink
	velocity.y = move_toward(velocity.y, target_climb, def.air_vertical_accel * delta)
	var flat := forward() * speed
	velocity.x = flat.x
	velocity.z = flat.z


## Turns the heading toward a horizontal direction at up to `rate` rad/s.
## Returns the angle still left to turn (signed).
func _turn_toward(direction: Vector3, rate: float, delta: float) -> float:
	var target_yaw := atan2(-direction.x, -direction.z)
	var diff := angle_difference(yaw, target_yaw)
	var turn := clampf(diff, -rate * delta, rate * delta)
	yaw = wrapf(yaw + turn, -PI, PI)
	return diff - turn

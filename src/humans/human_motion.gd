class_name HumanMotion
extends RefCounted
## How a human player moves: walk, run, jump, fall and swim. Plain rules, no
## scene tree: HumanBody feeds in its input, whether it stands on the floor
## and how deep its feet are in water, and moves by the velocity this
## gives. Modes are DragonMode's: GROUND, AIR (a jump or a fall), SWIM.
## See docs/design/human_player.md ("Part B").

## Submersion (m) a swimmer must come up to before it may walk out.
const WADE_OUT := 0.4
## Below this horizontal speed (m/s) it does not turn to face its way.
const TURN_SPEED := 0.3

var def: HumanPlayerDef
var mode: int = DragonMode.GROUND
var velocity := Vector3.ZERO
## Heading (rad): yaw 0 faces −Z, positive turns left (as DragonMotion).
var yaw := 0.0
## False while exhausted (or dead): no running, no jumping.
var sprint_allowed := true
## Speeds × this (slowed by an effect).
var speed_factor := 1.0
## This step a jump began (the server charges its stamina).
var jumped := false
## The horse it rides (Part D; null: on foot): its speeds and turning.
var horse: FaunaDef

var _jump_was := false


func _init(p_def: HumanPlayerDef = null) -> void:
	def = p_def if p_def != null else HumanPlayerDef.new()


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


## One physics step. `submersion`: how far the feet are below the water
## surface (m; negative out of water).
func step(input: DragonInput, on_floor: bool, submersion: float, delta: float) -> void:
	jumped = false
	var jump_pressed := input.flap and not _jump_was
	_jump_was = input.flap
	if submersion > def.float_depth or (mode == DragonMode.SWIM and submersion > WADE_OUT and not on_floor):
		mode = DragonMode.SWIM
	elif mode == DragonMode.SWIM:
		mode = DragonMode.GROUND if on_floor else DragonMode.AIR
	elif on_floor and velocity.y <= 0.01:
		mode = DragonMode.GROUND
	elif not on_floor:
		mode = DragonMode.AIR
	match mode:
		DragonMode.SWIM:
			_swim(input, submersion, delta)
		DragonMode.GROUND:
			_walk(input, delta, 1.0)
			velocity.y = 0.0
			if jump_pressed and sprint_allowed and horse == null:
				velocity.y = def.jump_speed
				mode = DragonMode.AIR
				jumped = true
		_:
			_walk(input, delta, def.air_control)
			velocity.y = maxf(velocity.y - def.gravity * delta, -def.max_fall_speed)
	_face(input, delta)


## Flat speed it wants: run with sprint held (and allowed), else walk.
func wanted_speed(sprint: bool) -> float:
	if horse != null:
		# A trot, or a gallop (a horse does not tire).
		return RideRules.speed(horse, sprint) * speed_factor
	return (def.run_speed if sprint and sprint_allowed else def.walk_speed) * speed_factor


func _walk(input: DragonInput, delta: float, control: float) -> void:
	var want := input.wanted_direction() * wanted_speed(input.sprint)
	if horse != null:
		# A horse goes the way it faces and turns (at its rate) toward the
		# way asked for (_face).
		want = Vector3(-sin(yaw), 0.0, -cos(yaw)) * want.length()
	var accel := RideRules.ACCEL if horse != null else def.ground_accel
	var flat := Vector3(velocity.x, 0.0, velocity.z).move_toward(want, accel * control * delta)
	velocity.x = flat.x
	velocity.z = flat.z


## At the surface (feet `float_depth` under); descend dives, flap comes up.
func _swim(input: DragonInput, submersion: float, delta: float) -> void:
	var speed := (def.swim_sprint_speed if input.sprint and sprint_allowed else def.swim_speed) * speed_factor
	var want := input.wanted_direction() * speed
	var flat := Vector3(velocity.x, 0.0, velocity.z).move_toward(want, def.swim_accel * delta)
	velocity.x = flat.x
	velocity.z = flat.z
	var want_y := 0.0
	if input.descend:
		want_y = -def.swim_vertical_speed
	elif input.flap:
		want_y = def.swim_vertical_speed
	else:
		# Float up (or settle down) to the surface.
		want_y = clampf((submersion - def.float_depth) * 2.0, -def.swim_vertical_speed, def.swim_vertical_speed)
	if not input.descend and submersion < def.float_depth and want_y > 0.0:
		want_y = 0.0
	velocity.y = move_toward(velocity.y, want_y, def.swim_accel * 2.0 * delta)


## Turns to face the way it moves (standing still, as it faced).
func _face(input: DragonInput, delta: float) -> void:
	var dir := input.wanted_direction()
	if dir == Vector3.ZERO or horizontal_speed() < TURN_SPEED and mode != DragonMode.GROUND:
		return
	var want := atan2(-dir.x, -dir.z)
	var rate := horse.turn_rate if horse != null else def.turn_rate
	yaw = wrapf(yaw + clampf(angle_difference(yaw, want), -rate * delta, rate * delta), -PI, PI)


## Highest speed (m/s, any direction) these rules reach.
static func fastest_speed(p_def: HumanPlayerDef, p_horse: FaunaDef = null) -> float:
	var flat := maxf(p_def.run_speed, p_def.swim_sprint_speed)
	if p_horse != null:
		flat = maxf(flat, p_horse.run_speed)
	return flat + maxf(p_def.jump_speed, p_def.max_fall_speed)

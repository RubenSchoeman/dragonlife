class_name HumanMotion
extends RefCounted
## How a human player moves: walk, run, jump, fall, swim and climb. Plain
## rules, no scene tree: HumanBody feeds in its input, whether it stands on
## the floor, how deep its feet are in water and the ancient tree's wood
## near it (ClimbRules), and moves by the velocity this gives. Modes are
## DragonMode's: GROUND, AIR (a jump or a fall), SWIM, CLING (climbing).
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
## Climbing, it hauls itself up through the branches to the crown floor
## (ClimbRules.hauls): HumanBody moves it without collision meanwhile.
var hauling := false
## Pushed (a wing gust, a tail sweep): velocity (m/s) added to its own,
## fading to nothing over `knock_seconds` (`knock_left` of them left).
## HumanBody adds it to the move. See docs/design/wing_gust.md.
var knock := Vector3.ZERO
var knock_seconds := 1.0
var knock_left := 0.0
## Knocked down: seconds left lying there (no input, no climbing).
var down_left := 0.0

var _jump_was := false
var _still := DragonInput.new()


func _init(p_def: HumanPlayerDef = null) -> void:
	def = p_def if p_def != null else HumanPlayerDef.new()


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


## One physics step. `submersion`: how far the feet are below the water
## surface (m; negative out of water). `wood`: an ancient tree's surface
## near the body's middle (AncientTreeSite.surface_at; empty: none).
func step(input: DragonInput, on_floor: bool, submersion: float, delta: float, wood: Dictionary = {}) -> void:
	jumped = false
	knock_left = maxf(knock_left - delta, 0.0)
	down_left = maxf(down_left - delta, 0.0)
	if is_down():
		# Lying there: no keys, and it lets go of whatever it climbed.
		input = _still
		_jump_was = true
		if mode == DragonMode.CLING:
			mode = DragonMode.AIR
			hauling = false
	var jump_pressed := input.flap and not _jump_was
	_jump_was = input.flap
	if _climb(input, on_floor, submersion, jump_pressed, wood):
		return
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


## Climbing (CLING): holds on and crawls over the wood. Grabs it when it
## moves into steep wood; stands where the wood is a floor; lets go with a
## jump, at the bottom going down, or when the wood is gone. Returns
## whether it climbed this step.
func _climb(input: DragonInput, on_floor: bool, submersion: float, jump_pressed: bool, wood: Dictionary) -> bool:
	if hauling:
		if mode == DragonMode.CLING and ClimbRules.hauls(wood, input.move.y, true) and wood.has("haul_to"):
			var to: Vector3 = wood["haul_to"]
			if to.length() > ClimbRules.HAUL_DONE:
				velocity = to.normalized() * float(wood["speed"]) * speed_factor
				return true
			mode = DragonMode.GROUND
		hauling = false
		if mode == DragonMode.GROUND:
			velocity = Vector3.ZERO
			return true
	if mode != DragonMode.CLING:
		if horse != null or mode == DragonMode.SWIM or ClimbRules.is_floor(wood) \
				or not ClimbRules.grabs(wood, input.wanted_direction()):
			return false
		mode = DragonMode.CLING
		velocity = Vector3.ZERO
	if horse != null or submersion > def.float_depth or ClimbRules.lost(wood):
		mode = DragonMode.AIR
		return false
	if jump_pressed:
		velocity = (wood["normal"] as Vector3) * ClimbRules.PUSH_OFF + Vector3.UP * ClimbRules.PUSH_UP
		mode = DragonMode.AIR
		jumped = true
		return true
	if on_floor and (ClimbRules.is_floor(wood) or input.move.y < 0.0):
		mode = DragonMode.GROUND
		return false
	if ClimbRules.hauls(wood, input.move.y, false) and wood.has("haul_to"):
		hauling = true
		velocity = (wood["haul_to"] as Vector3).normalized() * float(wood["speed"]) * speed_factor
		return true
	velocity = ClimbRules.velocity(wood, input.move.y, input.move.x, float(wood["speed"]) * speed_factor)
	var n: Vector3 = wood["normal"]
	if Vector2(n.x, n.z).length() > 0.3:
		yaw = atan2(n.x, n.z)
	return true


## A push of `push_velocity` fading over `seconds` (replaces one on it).
func push(push_velocity: Vector3, seconds: float) -> void:
	if push_velocity.length_squared() < 0.0001:
		return
	knock = push_velocity
	knock_seconds = maxf(seconds, 0.05)
	knock_left = knock_seconds


## Velocity the push adds right now (fades linearly to zero).
func knock_velocity() -> Vector3:
	if knock_left <= 0.0:
		return Vector3.ZERO
	return knock * (knock_left / knock_seconds)


## Knocks it down for at least `seconds` (the longer of this and one on it).
func knock_down(seconds: float) -> void:
	down_left = maxf(down_left, seconds)


func is_down() -> bool:
	return down_left > 0.0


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

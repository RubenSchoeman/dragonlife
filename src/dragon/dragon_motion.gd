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
## Set false to forbid running, sprint-swimming and sprint-flying (out of
## stamina): the sprint key is then ignored.
var sprint_allowed := true
## Dead (Phase 5): no control at all. In the air it drops like a stone
## instead of gliding; on the ground and in water it slows to a stop.
var limp := false
## Share (0..1) of its carrying capacity the dragon has in its mouth: a full
## load halves flapping climb and speed.
var load := 0.0
## Slowed by an ability (frost): running, swimming and flapping speeds and
## the flapping climb are multiplied by this (gliding is not).
var speed_factor := 1.0

var _off_ground_time := 0.0

## Share of its speed a dragon keeps when it hits the water.
const WATER_ENTRY_DRAG := 0.35
## A swimming dragon starts walking when the bottom lifts it this far (m)
## above its floating depth.
const WADE_MARGIN := 0.25
## It can take off when within this distance (m) below its floating depth.
const SURFACE_MARGIN := 0.4
## Flying forward (W), the player's mouse pitch steers up and down
## (`DragonInput.pitch_steer`): looking this far (rad) from level does
## nothing...
const NOSE_DEADZONE := 0.12
## ...and this far is the steepest dive or climb.
const NOSE_FULL := 0.7
## Gliding: the steepest climb (rad above level) the nose can point the path.
const NOSE_UP_ANGLE := 0.5
## How fast (rad/s) a glide's path bends toward where the nose points.
const PATH_TURN_RATE := 1.2
## A glider that has lost all its speed points its path this steeply down
## (rad) to win it back.
const STALL_ANGLE := -1.2
## Flapping, nose up: m/s of climb per m/s of speed at full pitch (the wings
## pay with stamina).
const NOSE_CLIMB := 0.5


func _init(p_def: DragonDef = null) -> void:
	def = p_def if p_def != null else DragonDef.new()


## Unit vector the dragon faces.
func forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


## Advances one tick. `on_floor`: the body stands on something.
## `submersion`: how far the dragon's feet (its origin) are below the water
## surface in metres; zero or less when it is not in water.
func step(input: DragonInput, on_floor: bool, submersion: float, delta: float) -> void:
	var old_yaw := yaw
	var wants_flap := input.flap and flap_allowed
	var sprint := input.sprint and sprint_allowed
	flapping = false
	# Deep enough to float: start swimming (but not while leaping out).
	if mode != DragonMode.SWIM and submersion > def.float_depth and velocity.y <= 0.0:
		mode = DragonMode.SWIM
		velocity *= WATER_ENTRY_DRAG
	match mode:
		DragonMode.SWIM:
			if on_floor and submersion < def.float_depth - WADE_MARGIN:
				# The bottom has come up under the feet: walk.
				mode = DragonMode.GROUND
				_off_ground_time = 0.0
				_step_ground(input, sprint, on_floor, delta)
			elif wants_flap and submersion < def.float_depth + SURFACE_MARGIN:
				# At the surface: leap out and fly.
				mode = DragonMode.AIR
				velocity.y = def.takeoff_speed
				_step_air(input, wants_flap, sprint, delta)
			else:
				_step_swim(input, sprint, submersion, delta)
		DragonMode.GROUND:
			if wants_flap and _off_ground_time <= def.fall_grace:
				# Take off: jump, then the air rules take over.
				mode = DragonMode.AIR
				velocity.y = def.takeoff_speed
				_step_air(input, wants_flap, sprint, delta)
			else:
				_step_ground(input, sprint, on_floor, delta)
		DragonMode.AIR:
			if on_floor and not wants_flap:
				mode = DragonMode.GROUND
				_off_ground_time = 0.0
				_step_ground(input, sprint, on_floor, delta)
			else:
				_step_air(input, wants_flap, sprint, delta)
		DragonMode.CLING:
			if not input.bite or limp:
				# Let go: drop off the trunk (and glide away if in the air).
				mode = DragonMode.GROUND if on_floor else DragonMode.AIR
				_off_ground_time = 0.0 if on_floor else def.fall_grace + 1.0
			velocity = Vector3.ZERO
	turn_rate = angle_difference(old_yaw, yaw) / delta if delta > 0.0 else 0.0


func _step_ground(input: DragonInput, sprint: bool, on_floor: bool, delta: float) -> void:
	var wanted := input.wanted_direction()
	var target := Vector3.ZERO
	if wanted != Vector3.ZERO:
		var off := _turn_toward(wanted, def.ground_turn_rate, delta)
		var top := (def.run_speed if sprint else def.walk_speed) * speed_factor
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


func _step_swim(input: DragonInput, sprint: bool, submersion: float, delta: float) -> void:
	_off_ground_time = 0.0
	var wanted := input.wanted_direction()
	var target := Vector3.ZERO
	if wanted != Vector3.ZERO:
		var off := _turn_toward(wanted, def.swim_turn_rate, delta)
		var top := (def.swim_sprint_speed if sprint else def.swim_speed) * speed_factor
		target = forward() * top * wanted.length() * maxf(cos(off), 0.0)
	var horizontal := Vector3(velocity.x, 0.0, velocity.z).move_toward(target, def.swim_accel * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	var climb := 0.0
	if input.descend:
		climb = -def.swim_vertical_speed
	elif input.flap:
		# Under water the flap key swims up (no wing beats, no stamina).
		climb = def.swim_vertical_speed
	else:
		# Buoyancy: drift to the depth where the body floats at the surface.
		climb = clampf((submersion - def.float_depth) * 2.0, -def.swim_vertical_speed, def.swim_vertical_speed)
	if submersion < def.float_depth and climb > 0.0:
		climb = 0.0  # cannot swim up out of the water
	velocity.y = move_toward(velocity.y, climb, def.swim_accel * 2.0 * delta)


## Holds on to a tree trunk: no movement until the bite key is let go.
func start_cling() -> void:
	mode = DragonMode.CLING
	velocity = Vector3.ZERO
	flapping = false


## Simple "arcade" flight: forward speed and vertical speed each go toward a
## target that depends on what is held. See docs/design/dragon.md.
func _step_air(input: DragonInput, wants_flap: bool, sprint: bool, delta: float) -> void:
	flapping = wants_flap
	_off_ground_time = def.fall_grace + 1.0
	if limp:
		flapping = false
		var drift := Vector3(velocity.x, 0.0, velocity.z).move_toward(Vector3.ZERO, def.air_accel * 0.5 * delta)
		velocity = Vector3(drift.x, velocity.y - def.gravity * delta, drift.z)
		return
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

	if not flapping and not brake:
		_glide(input, delta)
		return

	var target_speed := def.glide_speed
	var target_climb := -def.glide_sink
	var diving := false
	if flapping:
		# No direction held: hover (and take off straight up).
		var power := (1.0 - 0.5 * clampf(load, 0.0, 1.0)) * speed_factor
		target_speed = (def.flap_sprint_speed if sprint else def.flap_speed) * wanted.length() * power
		target_climb = -def.flap_climb * 0.5 if input.descend else def.flap_climb * power
		if brake:
			target_speed = 0.0
	elif input.descend:
		diving = true
		target_speed = def.dive_speed
		target_climb = -def.dive_sink
	elif brake:
		target_speed = def.brake_speed
		target_climb = -def.brake_sink

	# Flapping forward, the mouse steers up and down (the wings pay).
	var nose := nose_of(input) if flapping and not brake and not input.descend else 0.0
	if nose < 0.0:
		target_speed = lerpf(target_speed, def.dive_speed, -nose)
		target_climb = lerpf(target_climb, -def.dive_sink, -nose)
		diving = nose < -0.5
	elif nose > 0.0:
		target_climb = maxf(target_climb, minf(nose * speed * NOSE_CLIMB, def.dive_speed * def.swoop_lift))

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


## Gliding (no wing beats, no braking): the dragon flies along a path. Its
## angle is the plain glide's, or where the player's nose points, or a dive
## (the descend key). Gravity speeds it up going down and slows it climbing;
## drag always takes some speed, so a climb never wins back all the height
## the dive cost. Too slow, the nose drops until the speed comes back.
func _glide(input: DragonInput, delta: float) -> void:
	var h := horizontal_speed()
	var s := Vector2(h, velocity.y).length()
	var plain := glide_angle(def)
	var dive := dive_angle(def)
	var target := plain
	var nose := nose_of(input)
	if input.descend:
		target = dive
	elif nose < 0.0:
		target = lerpf(plain, dive, -nose)
	elif nose > 0.0:
		target = lerpf(plain, NOSE_UP_ANGLE, nose)
	var stall := stall_speed(def)
	if s < stall:
		target = minf(target, lerpf(plain, STALL_ANGLE, 1.0 - s / stall))
	var path := target
	if s >= 1.0:
		path = move_toward(atan2(velocity.y, h), target, PATH_TURN_RATE * delta)
	s = maxf(s + (-def.gravity * sin(path) - glide_drag(def, s)) * delta, 0.0)
	var flat := forward() * s * cos(path)
	velocity = Vector3(flat.x, s * sin(path), flat.z)


## The plain glide's path angle (rad, negative = down): glide_speed forward
## for glide_sink down.
static func glide_angle(d: DragonDef) -> float:
	return -atan2(d.glide_sink, d.glide_speed)


## A dive's path angle: dive_speed forward for dive_sink down.
static func dive_angle(d: DragonDef) -> float:
	return minf(-atan2(d.dive_sink, d.dive_speed), glide_angle(d) - 0.05)


## Speed along the path below which a glider's nose drops (a stall).
static func stall_speed(d: DragonDef) -> float:
	return Vector2(d.glide_speed, d.glide_sink).length() * 0.6


## Air drag on a glider at `s` m/s along its path: it balances gravity on
## the plain glide's path at the glide's speed and on the dive's path at the
## dive's speed (so both settle at their speeds).
static func glide_drag(d: DragonDef, s: float) -> float:
	var s_glide := Vector2(d.glide_speed, d.glide_sink).length()
	var s_dive := Vector2(d.dive_speed, d.dive_sink).length()
	var pull_glide := d.gravity * sin(-glide_angle(d))
	var pull_dive := d.gravity * sin(-dive_angle(d))
	var power := 2.0
	if s_dive > s_glide * 1.01:
		power = clampf(log(pull_dive / pull_glide) / log(s_dive / s_glide), 1.0, 4.0)
	return pull_glide * pow(maxf(s, 0.0) / s_glide, power)


## Fastest climb (m/s) a glider can hold at `h` m/s forward: its steepest
## path. Slows it, so it does not last (server move check).
static func max_glide_climb(d: DragonDef, h: float) -> float:
	return maxf(h, 0.0) * tan(NOSE_UP_ANGLE)


## How far the mouse steers a forward flight up (+) or down (-), -1..1:
## zero unless the forward key is held (and only for a player's input); the camera's resting angle is level.
static func nose_of(input: DragonInput) -> float:
	if not input.pitch_steer or input.move.y < 0.3:
		return 0.0
	var p := input.look_pitch
	if absf(p) <= NOSE_DEADZONE:
		return 0.0
	return clampf((absf(p) - NOSE_DEADZONE) / (NOSE_FULL - NOSE_DEADZONE), 0.0, 1.0) * signf(p)


## Turns the heading toward a horizontal direction at up to `rate` rad/s.
## Returns the angle still left to turn (signed).
func _turn_toward(direction: Vector3, rate: float, delta: float) -> float:
	var target_yaw := atan2(-direction.x, -direction.z)
	var diff := angle_difference(yaw, target_yaw)
	var turn := clampf(diff, -rate * delta, rate * delta)
	yaw = wrapf(yaw + turn, -PI, PI)
	return diff - turn

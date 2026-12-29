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

## Wings tucked in this tick (a stoop: much less drag, falls fast).
var tucked := false
## Bank angle (rad), positive = rolled to the left (A).
var roll := 0.0
## Heading change (rad) from banked turns not yet taken by the camera (the
## player's camera turns with the dragon; PlayerController).
var bank_turn := 0.0
var _off_ground_time := 0.0
## Climbing (docs/design/climbing.md): false forbids it (out of stamina, an
## egg); the surface the body is beside this tick (Dragon._climb_surface;
## empty: none looked for or found); how high (m) the feet must rise to top
## out over a ledge.
var climb_allowed := true
var surface: Dictionary = {}
var mantle_rise := 1.5
## Topping out: the height of the ledge's floor (world y; NAN unknown), set
## with `mantle_rise`, and the wall's normal when the hop began. The Dragon
## tips `climb_normal` from that wall onto the floor as the body rises past
## the lip, so the body lies forward onto the ledge, its front feet on it.
var mantle_floor_y := NAN
var mantle_wall := Vector3.ZERO
## The normal of the surface held (zero when not climbing), and the way the
## body faces along it (its "forward" on the surface; zero when not
## climbing). docs/design/gecko_climb.md.
var climb_normal := Vector3.ZERO
var climb_heading := Vector3.ZERO
## The surface's normal eased over ticks (DragonClimb.EDGE_EASE).
var _edge_target := Vector3.ZERO
## Hauling over a ledge: metres still to rise, and the speed gathered
## falling onto it once over.
var _haul_left := 0.0
var _haul_fall := 0.0
## Seconds held still on the surface (climbing, no move key, hardly moving).
var still_time := 0.0
var _climb_cooldown := 0.0
var _mantle := 0.0
var _mantle_in := Vector3.ZERO
var _flap_was := false

## Every dragon's air_drift times this (console `drift`, for tuning).
static var drift_scale := 1.0

## Share of its speed a dragon keeps when it hits the water.
const WATER_ENTRY_DRAG := 0.35
## A swimming dragon starts walking when the bottom lifts it this far (m)
## above its floating depth.
const WADE_MARGIN := 0.25
## It can take off when within this distance (m) below its floating depth.
const SURFACE_MARGIN := 0.4
## Flying forward (W), the player's mouse pitch steers up and down
## (`DragonInput.player_flight`): looking this far (rad) from level does
## nothing...
const NOSE_DEADZONE := 0.12
## ...and this far up is the steepest climb, this far down straight down
## (the camera can look about 1.05 rad below its resting angle).
const NOSE_FULL := 0.7
const NOSE_FULL_DOWN := 1.0
## Glide drag grows with speed to this power (lower: a pull-up out of a
## fast dive loses speed more slowly).
const DRAG_POWER := 1.3
## Wings tucked (a stoop): drag times this, and the path is held at least
## this share of the way from the plain glide to straight down.
const TUCK_DRAG := 0.3
const TUCK_DROP := 0.35
## A/D in the air (the player): the bank angle (rad) held, how fast (rad/s)
## the dragon rolls into it and out of it, and the fastest banked turn
## (rad/s). A banked turn's rate is gravity × tan(bank) / speed.
const MAX_BANK := 1.1
const ROLL_RATE := 2.2
const MAX_BANK_TURN := 1.6
## Below this share of the glide speed, flapping, A/D still turn on the spot
## (hovering) instead of banking.
const HOVER_SHARE := 0.5
## Gliding: the steepest climb (rad above level) the nose can point the path.
const NOSE_UP_ANGLE := 0.5
## How fast (rad/s) a glide's path bends toward where the nose points.
const PATH_TURN_RATE := 1.2
## A glider that has lost all its speed points its path this steeply down
## (rad) to win it back.
const STALL_ANGLE := -1.2
## Drift never lets the path lag the heading by more than this (rad).
const MAX_DRIFT_ANGLE := 0.6

## How fast (1/s) a player's flight heading eases toward the look.
const AIR_TURN_EASE := 8.0

## The upward speed (m/s) of a step-up to start this tick (0: none).
var _step_hop := 0.0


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
	tucked = false
	var flap_pressed := input.flap and not _flap_was
	_flap_was = input.flap
	_climb_cooldown = maxf(_climb_cooldown - delta, 0.0)
	var step_up := (mode == DragonMode.GROUND or mode == DragonMode.AIR) and not limp \
			and DragonClimb.is_step(surface, def.leg_length) and DragonClimb.grabs(surface, forward(), input.move, velocity)
	if step_up and mode == DragonMode.GROUND and on_floor:
		# Only a step: up it on its feet, still facing the way it goes.
		_step_hop = DragonClimb.step_speed(float(surface.get("step_rise", surface["step"])), def.gravity)
	if not step_up and (mode == DragonMode.GROUND or mode == DragonMode.AIR) and climb_allowed and not limp \
			and _climb_cooldown == 0.0 and DragonClimb.grabs(surface, forward(), input.move, velocity):
		start_cling()
		flap_pressed = false  # a flap held while flying in does not push off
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
			_step_climb(input, sprint, flap_pressed, on_floor, delta)
	if mode == DragonMode.CLING and input.move == Vector2.ZERO and velocity.length() < DragonClimb.HANG_SPEED:
		still_time += delta
	else:
		still_time = 0.0
	if mode != DragonMode.CLING:
		climb_normal = Vector3.ZERO
		climb_heading = Vector3.ZERO
		_edge_target = Vector3.ZERO
		_mantle = 0.0
		mantle_wall = Vector3.ZERO
		mantle_floor_y = NAN
	if mode != DragonMode.AIR:
		roll = 0.0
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
	if _step_hop > 0.0:
		# Stepping up a ledge (DragonClimb.is_step): a hop, not a fall, so
		# the wings stay folded until it lands on the step.
		velocity.y = _step_hop
		_off_ground_time = -2.0 * _step_hop / def.gravity
		_step_hop = 0.0
	elif on_floor:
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


## Hopping over a ledge at the top of a climb.
func mantling() -> bool:
	return mode == DragonMode.CLING and _mantle > 0.0


## Resting on the surface it clings to: still for DragonSleep.REST_DELAY.
func resting() -> bool:
	return mode == DragonMode.CLING and still_time >= DragonSleep.REST_DELAY


## Grabs the surface (`surface`) and starts climbing it.
func start_cling() -> void:
	mode = DragonMode.CLING
	velocity = Vector3.ZERO
	flapping = false
	_mantle = 0.0


## Climbing: crawls over the surface; tops out over a ledge, stands up where
## it becomes a floor, lets go with flap or descend, or when the surface is
## lost or the dragon can no longer hold on. See docs/design/climbing.md.
func _step_climb(input: DragonInput, sprint: bool, flap_pressed: bool, on_floor: bool, delta: float) -> void:
	_off_ground_time = 0.0
	if _mantle > 0.0:
		# Hauling over a ledge: straight up until the feet clear it, then on
		# onto it (DragonClimb.haul).
		_mantle -= delta
		var up_speed := def.climb_speed * speed_factor
		if _haul_left > 0.0:
			_haul_left -= up_speed * DragonClimb.HAUL_UP * delta
		else:
			_haul_fall += def.gravity * delta
		velocity = DragonClimb.haul(_mantle_in, _haul_left, up_speed, _haul_fall)
		if (on_floor and _haul_left <= 0.0) or _mantle <= 0.0:
			_leave_climb(on_floor)
		return
	if limp or not climb_allowed:
		_leave_climb(on_floor)  # slips off
		return
	if bool(surface.get("ledge", false)) and input.move.y > DragonClimb.FORWARD and climb_normal != Vector3.ZERO:
		_mantle_in = DragonClimb.into_wall(climb_normal)
		_haul_left = mantle_rise + DragonClimb.MANTLE_CLEAR
		_haul_fall = 0.0
		mantle_wall = climb_normal
		_mantle = DragonClimb.haul_time(mantle_rise, def.climb_speed * speed_factor)
		velocity = DragonClimb.haul(_mantle_in, _haul_left, def.climb_speed * speed_factor, 0.0)
		return
	if DragonClimb.lost(surface):
		_leave_climb(on_floor)
		return
	var n: Vector3 = surface["normal"]
	if DragonClimb.is_floor(surface) or (on_floor and input.move.y < 0.0):
		_leave_climb(true)
		return
	if flap_pressed:
		velocity = DragonClimb.push_off(n)
		_leave_climb(false)
		return
	if input.descend:
		velocity = DragonClimb.drop(n)
		_leave_climb(false)
		return
	# Round an edge or into a corner the held normal turns toward the new
	# surface at most EDGE_TURN rad/s, carrying the heading round with it
	# (under a roof heading north, over its edge: up the face), so the
	# crawl goes round smoothly instead of flicking between the two faces
	# (owner play-test 2026-12-28: it shook at a roof's edge).
	var old := climb_normal
	# The surface found is eased first (it may flick between the faces of an
	# edge from tick to tick), then the held normal turns toward it.
	_edge_target = n if old == Vector3.ZERO or _edge_target == Vector3.ZERO \
			else DragonClimb.ease_toward(_edge_target, n, 1.0 - exp(-DragonClimb.EDGE_EASE * delta))
	n = DragonClimb.turn_normal(old, _edge_target, DragonClimb.EDGE_TURN * delta)
	if old != Vector3.ZERO and climb_heading != Vector3.ZERO:
		climb_heading = DragonClimb.carry_heading(old, n, climb_heading)
	climb_normal = n
	var held := surface.duplicate()
	held["normal"] = n
	# Faces into the surface (the body's pose turns it along it by the
	# heading), so the yaw and the normal give the pitch.
	var into := DragonClimb.facing_of(n, forward())
	yaw = atan2(-into.x, -into.z)
	# The look steers: the body turns toward where it looks along the
	# surface while it crawls (gecko_climb.md).
	climb_heading = DragonClimb.heading_on(n, climb_heading if climb_heading != Vector3.ZERO else DragonClimb.up_along(n, forward()))
	var look := input.view_direction()
	if input.move != Vector2.ZERO:
		var target := DragonClimb.forward_on(n, look, climb_heading)
		climb_heading = DragonClimb.turn_heading(n, climb_heading, target, def.ground_turn_rate * delta)
	var speed := def.climb_speed * speed_factor * (DragonClimb.SPRINT if sprint else 1.0)
	velocity = DragonClimb.velocity(held, climb_heading, input.move, speed, look)


## Stops climbing: stands (`on_floor`) or falls/flies (keeping `velocity`);
## no grabbing again for a moment.
func _leave_climb(on_floor: bool) -> void:
	mode = DragonMode.GROUND if on_floor else DragonMode.AIR
	_off_ground_time = 0.0 if on_floor else def.fall_grace + 1.0
	if on_floor:
		velocity.y = minf(velocity.y, 0.0)
	_climb_cooldown = DragonClimb.COOLDOWN
	_mantle = 0.0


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
	var speed := horizontal_speed()
	tucked = input.tuck and not flapping and not brake
	# The player's A/D bank instead of turning (except hovering): the bank
	# turns the dragon like an aeroplane.
	var banking := input.player_flight and not (flapping and speed < def.glide_speed * HOVER_SHARE)
	var bank_target := -input.move.x * MAX_BANK if banking else 0.0
	roll = move_toward(roll, bank_target, ROLL_RATE * delta)
	if banking:
		steer.move.x = 0.0
		var path_speed := maxf(Vector2(speed, velocity.y).length(), 8.0)
		var turn := clampf(def.gravity * tan(roll) / path_speed, -MAX_BANK_TURN, MAX_BANK_TURN) * delta
		yaw = wrapf(yaw + turn, -PI, PI)
		bank_turn += turn
	var wanted := steer.wanted_direction()
	if wanted != Vector3.ZERO:
		# Slow flight (hovering) can turn on the spot; fast flight turns wide.
		var rate := lerpf(def.air_turn_rate * 2.0, def.air_turn_rate, clampf(speed / def.glide_speed, 0.0, 1.0))
		# The player's look eases the heading round (AIR_TURN_EASE) rather
		# than snapping to it each tick: a slow mouse sends 0, 1 or 2 counts
		# a tick, and the heading, the bank and the tail jittered with them
		# (owner play-test 2026-12-29).
		_turn_toward(wanted, rate, delta, AIR_TURN_EASE if input.player_flight else 0.0)

	if not flapping and not brake:
		_glide(input, delta)
		return

	var target_speed := def.glide_speed
	var target_climb := -def.glide_sink
	var diving := false
	var power := (1.0 - 0.5 * clampf(load, 0.0, 1.0)) * speed_factor
	if flapping:
		# No direction held: hover (and take off straight up).
		target_speed = (def.flap_sprint_speed if sprint else def.flap_speed) * wanted.length() * power
		target_climb = -def.flap_climb * 0.5 if input.descend else def.flap_climb * power
		if brake:
			target_speed = 0.0
		elif input.player_flight and wanted != Vector3.ZERO and not input.descend:
			# The player flapping forward flies where it looks: level is just
			# faster, up climbs (no faster than its climb speed), down dives.
			var aim := look_angle(input)
			var v := (def.flap_cruise_speed * (def.flap_sprint_speed / maxf(def.flap_speed, 0.1) if sprint else 1.0)) * power
			target_speed = v * cos(aim)
			target_climb = clampf(v * sin(aim), -v, def.flap_climb * power)
			diving = aim < -0.5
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
	if flapping:
		# Wing beats never climb faster than the dragon's climb speed.
		target_climb = minf(target_climb, def.flap_climb * power)
	velocity.y = move_toward(velocity.y, target_climb, def.air_vertical_accel * delta)
	var flat := _air_flat(speed, delta)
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
	var target := plain
	var nose := nose_of(input)
	if input.descend:
		target = dive_angle(def)
	elif nose < 0.0:
		target = lerpf(plain, -PI * 0.5, -nose)
	elif nose > 0.0:
		target = lerpf(plain, NOSE_UP_ANGLE, nose)
	if tucked:
		# No lift with the wings in: it drops, the faster the steeper.
		target = minf(target, lerpf(plain, -PI * 0.5, TUCK_DROP))
	var stall := stall_speed(def)
	if s < stall:
		target = minf(target, lerpf(plain, STALL_ANGLE, 1.0 - s / stall))
	var path := target
	if s >= 1.0:
		# Faster, the wings have more lift: the path bends faster.
		var bend := PATH_TURN_RATE * clampf(s / Vector2(def.glide_speed, def.glide_sink).length(), 0.5, 2.0)
		path = move_toward(atan2(velocity.y, h), target, bend * delta)
	s += (-def.gravity * sin(path) - glide_drag(def, s, tucked, path > 0.0)) * delta
	s = clampf(s, 0.0, def.stoop_speed)
	var flat := _air_flat(s * cos(path), delta)
	velocity = Vector3(flat.x, s * sin(path), flat.z)


## Horizontal velocity of `speed` m/s for a flier: along the heading, but
## with drift the path swings toward the heading over air_drift seconds
## instead of at once (the body slides wide of a turn).
func _air_flat(speed: float, delta: float) -> Vector3:
	var fwd := forward()
	var h := horizontal_speed()
	var tau := drift_time(def, h)
	if tau <= 0.0 or h < 1.0 or speed <= 0.0:
		return fwd * speed
	var travel := Vector3(velocity.x, 0.0, velocity.z) / h
	var slip := drift_slip(travel.signed_angle_to(fwd, Vector3.UP), tau, delta)
	return fwd.rotated(Vector3.UP, -slip) * speed


## Drift time constant (s) at `h` m/s forward: air_drift × drift_scale at
## glide speed and above, less when slower.
static func drift_time(d: DragonDef, h: float) -> float:
	return maxf(d.air_drift, 0.0) * maxf(drift_scale, 0.0) * clampf(h / maxf(d.glide_speed, 0.1), 0.0, 1.0)


## Angle (rad) the path still lags the heading after one step, from `slip`
## before it: it shrinks by e every `tau` seconds, never above MAX_DRIFT_ANGLE.
static func drift_slip(slip: float, tau: float, delta: float) -> float:
	if tau <= 0.0:
		return 0.0
	return clampf(slip * exp(-delta / tau), -MAX_DRIFT_ANGLE, MAX_DRIFT_ANGLE)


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
## the plain glide's path at the glide's speed (so a plain glide settles
## there) and grows as speed^DRAG_POWER; much less with the wings tucked.
## `climbing` fast (a zoom climb out of a dive) it is less too: zoom_drag.
static func glide_drag(d: DragonDef, s: float, tucked_in: bool = false, climbing: bool = false) -> float:
	var s_glide := Vector2(d.glide_speed, d.glide_sink).length()
	var pull_glide := d.gravity * sin(-glide_angle(d))
	var f := TUCK_DRAG if tucked_in else 1.0
	if climbing:
		f *= lerpf(1.0, d.zoom_drag, clampf(s / s_glide - 1.0, 0.0, 1.0))
	return pull_glide * pow(maxf(s, 0.0) / s_glide, DRAG_POWER) * f


## Fastest climb (m/s) a glider can hold at `h` m/s forward: its steepest
## path. Slows it, so it does not last (server move check).
static func max_glide_climb(d: DragonDef, h: float) -> float:
	return maxf(h, 0.0) * tan(NOSE_UP_ANGLE)


## How far the mouse steers a forward flight up (+) or down (-), -1..1:
## zero unless the forward key is held (and only for a player's input); the camera's resting angle is level.
static func nose_of(input: DragonInput) -> float:
	if not input.player_flight or input.move.y < 0.3:
		return 0.0
	var p := input.look_pitch
	if absf(p) <= NOSE_DEADZONE:
		return 0.0
	var full := NOSE_FULL if p > 0.0 else NOSE_FULL_DOWN
	return clampf((absf(p) - NOSE_DEADZONE) / (full - NOSE_DEADZONE), 0.0, 1.0) * signf(p)


## Where the player looks, as a flight angle (rad, + up): the camera's
## resting angle is level, with a small dead zone round it.
static func look_angle(input: DragonInput) -> float:
	var p := input.look_pitch
	return clampf(signf(p) * maxf(absf(p) - NOSE_DEADZONE, 0.0), -1.4, 1.4)


## Turns the heading toward a horizontal direction at up to `rate` rad/s.
## Returns the angle still left to turn (signed).
## `ease` > 0: turns only that share per second of what is left (1/s), so
## it follows a jittery target smoothly.
func _turn_toward(direction: Vector3, rate: float, delta: float, ease := 0.0) -> float:
	var target_yaw := atan2(-direction.x, -direction.z)
	var diff := angle_difference(yaw, target_yaw)
	var step := diff * (1.0 - exp(-ease * delta)) if ease > 0.0 else diff
	var turn := clampf(step, -rate * delta, rate * delta)
	yaw = wrapf(yaw + turn, -PI, PI)
	return diff - turn

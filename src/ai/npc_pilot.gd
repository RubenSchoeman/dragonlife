class_name NpcPilot
extends RefCounted
## Moves an NPC dragon without physics: it follows the ground worked out
## from the terrain formula and the edit log (CreatureTerrain; a dedicated
## server has no voxel collision) and flies over it. Plain class. Each tick
## its owner gives an order (a point to go to; walk, run or fly) and copies
## `position`, `yaw`, `velocity`, `mode` and `flapping` to the Dragon node.
## See docs/design/life_cycle.md, "Mother".

## On foot it stops this close to its target (m).
const ARRIVE := 0.6
## On foot, a floor more than this far under it (m: off a tree's branch)
## puts it in the air.
const DROP_TO_AIR := 3.0
## Cruising, it stays at least this high over the ground below and ahead (m).
const CLEARANCE := 12.0
## It looks this far ahead (m, twice) for rising ground while cruising.
const LOOK_AHEAD := 20.0
## Landing: metres of height kept per metre still to fly.
const LAND_SLOPE := 0.5
## Fastest it comes down when landing (m/s).
const LAND_SINK := 8.0
## It still sinks this fast (m/s) when it reaches the ground.
const TOUCH_DOWN_SINK := 1.0

var def: DragonDef
var terrain: CreatureTerrain
var position := Vector3.ZERO
## Heading, radians (as DragonMotion.yaw).
var yaw := 0.0
var velocity := Vector3.ZERO
var mode: int = DragonMode.GROUND
var flapping := false
## How fast the heading changed in the last step, rad/s (for animation).
var turn_rate := 0.0
## Set by its owner before each step: times its speeds (slowed by frost),
## and a velocity (m/s) that shoves it along (a water jet), as
## StatusEffects gives them.
var speed_factor := 1.0
## Set by its owner before each step: share of its flight speed it flies at
## (a wild dragon chasing another through the air holds back).
var pace := 1.0
var knock := Vector3.ZERO


func _init(p_def: DragonDef = null, p_terrain: CreatureTerrain = null) -> void:
	def = p_def if p_def != null else DragonDef.new()
	terrain = p_terrain if p_terrain != null else CreatureTerrain.new()


## Puts it at `pos` facing `p_yaw`, flying or on the ground under `pos`.
func place(pos: Vector3, p_yaw: float, airborne: bool) -> void:
	position = pos
	yaw = p_yaw
	velocity = Vector3.ZERO
	flapping = airborne
	if airborne:
		position.y = maxf(pos.y, floor_at(pos.x, pos.z))
		mode = DragonMode.AIR
	else:
		_stand(true)


## Where its feet rest at (x, z): the ground, or its floating depth in
## deeper water. Given its height `y`, a floor up in an ancient tree under
## it counts (CreatureTerrain.sample_near).
func floor_at(x: float, z: float, y: float = NAN) -> float:
	var ground := terrain.sample(x, z).x if is_nan(y) else terrain.sample_near(x, z, y).x
	return maxf(ground, TerrainShape.SEA_LEVEL - def.float_depth)


func on_ground() -> bool:
	return mode != DragonMode.AIR


func forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


## Horizontal distance (m) to a point.
func distance_to(point: Vector3) -> float:
	return Vector2(point.x - position.x, point.z - position.z).length()


## One tick. `target`: where to go (Vector3.INF = stay). `fly`: cruise there
## at the target's height (taking off first); false = go on foot, and if in
## the air, land there. `run`: on foot, run. `face_yaw`: standing still,
## turn to this heading (NAN = keep it).
func step(target: Vector3, fly: bool, run: bool, delta: float, face_yaw: float = NAN) -> void:
	var old_yaw := yaw
	flapping = false
	if mode != DragonMode.AIR and fly and target != Vector3.INF:
		mode = DragonMode.AIR
		velocity.y = def.takeoff_speed
	if mode == DragonMode.AIR:
		_fly(target, fly, delta)
	else:
		_walk(target, run, delta, face_yaw)
	turn_rate = angle_difference(old_yaw, yaw) / delta if delta > 0.0 else 0.0


func _walk(target: Vector3, run: bool, delta: float, face_yaw: float) -> void:
	var swimming := mode == DragonMode.SWIM
	var want := 0.0
	if target != Vector3.INF and distance_to(target) > ARRIVE:
		var to := Vector3(target.x - position.x, 0.0, target.z - position.z)
		var off := _turn_toward(atan2(-to.x, -to.z), def.swim_turn_rate if swimming else def.ground_turn_rate, delta)
		var top := ((def.swim_sprint_speed if run else def.swim_speed) if swimming else (def.run_speed if run else def.walk_speed)) * speed_factor
		# It walks the way it faces, and slows down to stop on the spot.
		want = minf(top * maxf(cos(off), 0.0), to.length() * 4.0)
	elif not is_nan(face_yaw):
		_turn_toward(face_yaw, def.ground_turn_rate, delta)
	var flat := Vector3(velocity.x, 0.0, velocity.z).move_toward(forward() * want, (def.swim_accel if swimming else def.ground_accel) * delta)
	position += (flat + Vector3(knock.x, 0.0, knock.z)) * delta
	velocity = flat
	_stand()


## Feet on the floor here; swimming where the water is deep enough to float.
## Walked off a raised floor (a tree's branch), it is in the air and falls
## (not when `snap`: put on the floor under it).
func _stand(snap: bool = false) -> void:
	var ground := terrain.sample_near(position.x, position.z, position.y).x
	var afloat := TerrainShape.SEA_LEVEL - def.float_depth
	if not snap and position.y - maxf(ground, afloat) > DROP_TO_AIR:
		mode = DragonMode.AIR
		velocity.y = 0.0
		return
	position.y = maxf(ground, afloat)
	velocity.y = 0.0
	mode = DragonMode.SWIM if ground < afloat else DragonMode.GROUND


func _fly(target: Vector3, cruise: bool, delta: float) -> void:
	flapping = true
	var speed := Vector2(velocity.x, velocity.z).length()
	var dist := 0.0
	if target != Vector3.INF:
		dist = distance_to(target)
		if dist > 0.5:
			var rate := lerpf(def.air_turn_rate * 2.0, def.air_turn_rate, clampf(speed / def.glide_speed, 0.0, 1.0))
			_turn_toward(atan2(-(target.x - position.x), -(target.z - position.z)), rate, delta)
	var here := floor_at(position.x, position.z, position.y)
	var want_speed := 0.0
	var want_y := here
	if cruise and target != Vector3.INF:
		want_speed = def.flap_speed * pace
		# Over whatever rises ahead as well.
		var high := here
		for i: int in [1, 2]:
			var ahead: Vector3 = position + forward() * (LOOK_AHEAD * i)
			high = maxf(high, floor_at(ahead.x, ahead.z))
		want_y = maxf(target.y, high + CLEARANCE)
		if want_y - position.y > CLEARANCE:
			# A lot to climb: slow down rather than fly into the slope.
			want_speed *= 0.4
	else:
		# Landing: slower and lower the nearer the target is.
		want_speed = minf(def.flap_speed, dist * 0.6 + 1.0) if dist > ARRIVE else 0.0
		want_y = here + minf(dist * LAND_SLOPE, CLEARANCE * 2.0)
	speed = move_toward(speed, want_speed * speed_factor, def.air_accel * delta)
	# Landing, it keeps sinking a little to the end, so it does touch down.
	var climb := clampf((want_y - position.y) * 2.0 - (0.0 if cruise else TOUCH_DOWN_SINK), -LAND_SINK, def.flap_climb)
	velocity = forward() * speed + Vector3.UP * move_toward(velocity.y, climb, def.air_vertical_accel * delta)
	position += (velocity + knock) * delta
	var floor := floor_at(position.x, position.z, position.y)
	if position.y <= floor:
		position.y = floor
		velocity.y = maxf(velocity.y, 0.0)
		if not cruise:
			# Touched down: on foot from here.
			flapping = false
			_stand()


## Turns toward a heading at up to `rate` rad/s; returns the angle left.
func _turn_toward(target_yaw: float, rate: float, delta: float) -> float:
	var diff := angle_difference(yaw, target_yaw)
	var turn := clampf(diff, -rate * delta, rate * delta)
	yaw = wrapf(yaw + turn, -PI, PI)
	return diff - turn

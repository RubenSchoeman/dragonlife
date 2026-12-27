class_name MoveCheck
extends RefCounted
## Server sanity check of the moves a client reports for its own dragon
## (clients run their own movement; see docs/design/networking.md). Plain
## rules; the Session feeds in positions, times and terrain samples.

## Allowed speed is the fastest the dragon type can go, times this.
const SPEED_MARGIN := 1.5
## Metres always allowed on top (rounding, a bump off a slope).
const SLACK := 3.0
## Voxel value at the body centre below which the dragon counts as buried.
const BURIED_SDF := -1.5
## A client may claim at most this much more time passed than the server saw.
const CLOCK_SLACK := 1.0

var max_speed := 0.0
## A storm's wind (m/s) allowed on top while the player is in one
## (StormWind.max_speed; Session sets it before each check).
var wind_slack := 0.0


func _init(def: DragonDef = null) -> void:
	if def == null:
		def = DragonDef.new()
	max_speed = fastest_speed(def)


## The check for a player's body (its own top speed).
static func for_body(body: PlayerBody) -> MoveCheck:
	var check := MoveCheck.new()
	check.max_speed = body.fastest_speed()
	return check


## Highest speed (m/s, any direction) the movement rules can reach, with
## room to spare: fastest horizontal plus fastest vertical.
static func fastest_speed(def: DragonDef) -> float:
	var flat := maxf(maxf(def.dive_speed, def.flap_sprint_speed), maxf(def.run_speed, def.swim_sprint_speed))
	# A stoop: up to stoop_speed along its path, any direction.
	flat = maxf(flat, def.stoop_speed)
	flat = maxf(flat, def.flap_cruise_speed * def.flap_sprint_speed / maxf(def.flap_speed, 0.1))
	var up := maxf(maxf(def.takeoff_speed, def.flap_climb), def.dive_speed * def.swoop_lift)
	# A glider pulling up out of a dive.
	up = maxf(up, Vector2(def.dive_speed, def.dive_sink).length() * sin(DragonMotion.NOSE_UP_ANGLE))
	var down := maxf(def.dive_sink, def.glide_sink + def.stall_sink)
	return flat + maxf(up, down)


## Seconds to allow for a move: the client's own count of ticks, but never
## more than the server itself saw pass (plus CLOCK_SLACK).
static func move_seconds(client_ticks: int, server_ticks: int, ticks_per_second: float) -> float:
	var claimed := maxf(float(client_ticks), 0.0) / ticks_per_second
	var seen := maxf(float(server_ticks), 0.0) / ticks_per_second
	return minf(claimed, seen + CLOCK_SLACK)


func allowed_distance(seconds: float) -> float:
	return (max_speed * SPEED_MARGIN + wind_slack) * seconds + SLACK


func move_ok(from: Vector3, to: Vector3, seconds: float) -> bool:
	return from.distance_to(to) <= allowed_distance(seconds)


## Seconds a player may still flap after the server found it exhausted
## (the news takes a moment to reach its client).
const FLAP_GRACE := 1.0
## Climb (m/s) allowed on top of what gliding and swooping explain.
const CLIMB_SLACK := 2.0
## Gliding, speed above this share of the glide's can show as a climb.
const GLIDE_CLIMB_FROM := 0.8
## Share of each new report in the smoothed climb rate (one bump over the
## ground lifts the body for a tick; a real climb lasts).
const CLIMB_SMOOTHING := 0.1


## Climb (m/s) a glider can keep up without wing beats: pulling its nose
## up costs speed, so only speed well above a glide's lasts long enough to
## show in the smoothed climb (DragonMotion._glide).
static func unpowered_climb(def: DragonDef, horizontal_speed: float) -> float:
	return DragonMotion.max_glide_climb(def, horizontal_speed - def.glide_speed * GLIDE_CLIMB_FROM)


## Whether a reported move is allowed for a dragon that cannot flap
## (`exhausted_seconds`: how long the server has known; < 0 = not
## exhausted). `climb`: smoothed metres risen per second (`smooth_climb`);
## checked only when both states are in the air.
static func flap_ok(def: DragonDef, exhausted_seconds: float, from: DragonState, to: DragonState, climb: float) -> bool:
	if exhausted_seconds < FLAP_GRACE:
		return true
	if to.flapping:
		return false
	if from.mode != DragonMode.AIR or to.mode != DragonMode.AIR:
		return true
	var speed := Vector2(to.velocity.x, to.velocity.z).length()
	var limit := unpowered_climb(def, speed) + CLIMB_SLACK
	return climb <= limit


## Climbing a surface (CLING before and after): once the server has known
## for FLAP_GRACE that the dragon is exhausted, it may not still be rising
## faster than EXHAUSTED_CLIMB (smoothed m/s). See docs/design/climbing.md.
const EXHAUSTED_CLIMB := 0.5


static func climb_ok(exhausted_seconds: float, from: DragonState, to: DragonState, climb: float) -> bool:
	if exhausted_seconds < FLAP_GRACE or from.mode != DragonMode.CLING or to.mode != DragonMode.CLING:
		return true
	return climb <= EXHAUSTED_CLIMB


## Next smoothed climb rate after a move rising at `climb` m/s; flight or
## climbing (CLING), the same mode before and after (anything else resets it).
static func smooth_climb(previous: float, from: DragonState, to: DragonState, climb: float) -> float:
	if from.mode != to.mode or (to.mode != DragonMode.AIR and to.mode != DragonMode.CLING):
		return 0.0
	return lerpf(previous, climb, CLIMB_SMOOTHING)


## `sdf`: voxel value at the body centre (negative = inside solid ground).
static func is_buried(sdf: float) -> bool:
	return sdf < BURIED_SDF

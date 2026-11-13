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


func _init(def: DragonDef = null) -> void:
	if def == null:
		def = DragonDef.new()
	max_speed = fastest_speed(def)


## Highest speed (m/s, any direction) the movement rules can reach, with
## room to spare: fastest horizontal plus fastest vertical.
static func fastest_speed(def: DragonDef) -> float:
	var flat := maxf(maxf(def.dive_speed, def.flap_sprint_speed), maxf(def.run_speed, def.swim_sprint_speed))
	var up := maxf(maxf(def.takeoff_speed, def.flap_climb), def.dive_speed * def.swoop_lift)
	var down := maxf(def.dive_sink, def.glide_sink + def.stall_sink)
	return flat + maxf(up, down)


## Seconds to allow for a move: the client's own count of ticks, but never
## more than the server itself saw pass (plus CLOCK_SLACK).
static func move_seconds(client_ticks: int, server_ticks: int, ticks_per_second: float) -> float:
	var claimed := maxf(float(client_ticks), 0.0) / ticks_per_second
	var seen := maxf(float(server_ticks), 0.0) / ticks_per_second
	return minf(claimed, seen + CLOCK_SLACK)


func allowed_distance(seconds: float) -> float:
	return max_speed * SPEED_MARGIN * seconds + SLACK


func move_ok(from: Vector3, to: Vector3, seconds: float) -> bool:
	return from.distance_to(to) <= allowed_distance(seconds)


## `sdf`: voxel value at the body centre (negative = inside solid ground).
static func is_buried(sdf: float) -> bool:
	return sdf < BURIED_SDF

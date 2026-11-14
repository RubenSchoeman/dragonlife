class_name WorldClock
extends RefCounted
## In-game time. Plain class; the server owns it (synced to clients in Phase 3).
## A day is `day_length` real seconds (20 minutes by default, see DECISIONS.md).

const DEFAULT_DAY_LENGTH := 1200.0

## Real seconds per in-game day.
var day_length := DEFAULT_DAY_LENGTH
## Multiplier on the passing of time (debug and difficulty; 0 freezes time).
## Saved with the world.
var time_scale := 1.0
## Fast forward from the time menu (singleplayer: 1, 2, 4 or 8). Not saved:
## a game always starts again at normal speed.
var speed := 1.0
## In-game time since the world began, in real seconds at scale 1. Hour 0 of
## day 0 is second 0.
var seconds := 0.0


func _init(start_hour: float = 8.0) -> void:
	seconds = start_hour / 24.0 * day_length


func advance(delta: float) -> void:
	seconds += delta * rate()


## How fast in-game time passes now: the time scale times the fast forward.
## Everything that runs on in-game time (growth, rotting, NPC hours) uses this.
func rate() -> float:
	return time_scale * speed


## Whole days since the world began.
func day() -> int:
	return floori(seconds / day_length)


## Time of day, 0 up to (not including) 24.
func hour() -> float:
	return fposmod(seconds / day_length, 1.0) * 24.0


## Moves time forward to the next moment it is `target` o'clock (never back,
## so day-based things like growth cannot be undone).
func set_hour(target: float) -> void:
	var ahead := fposmod(target - hour(), 24.0)
	seconds += ahead / 24.0 * day_length


## Height of the sun: 1 at noon, 0 at 6:00 and 18:00, -1 at midnight.
func sun_height() -> float:
	return sin((hour() - 6.0) / 24.0 * TAU)


## 0 at night, 1 in full daylight, with a smooth dawn and dusk.
func daylight() -> float:
	return smoothstep(-0.25, 0.2, sun_height())


func is_night() -> bool:
	return sun_height() < -0.1

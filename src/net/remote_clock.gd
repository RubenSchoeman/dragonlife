class_name RemoteClock
extends RefCounted
## Converts another machine's tick numbers into local tick numbers. Every
## message stamped with a remote tick gives a guess of the offset (local tick
## at arrival minus remote tick); the offset follows the guesses smoothly so
## network jitter does not shake remote dragons, and jumps when far off.

## Offset error (ticks) beyond which the clock jumps instead of easing.
const SNAP_TICKS := 30.0
## Share of each new guess taken in.
const SMOOTHING := 0.05

var offset := 0.0
var _started := false


func is_started() -> bool:
	return _started


func observe(remote_tick: int, local_tick: int) -> void:
	var guess := float(local_tick - remote_tick)
	if not _started or absf(guess - offset) > SNAP_TICKS:
		offset = guess
		_started = true
	else:
		offset += (guess - offset) * SMOOTHING


func to_local(remote_tick: int) -> float:
	return float(remote_tick) + offset

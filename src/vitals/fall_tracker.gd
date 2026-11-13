class_name FallTracker
extends RefCounted
## Spots a hard landing. Fed the dragon's mode and vertical speed after each
## physics tick; on the tick it touches down from the air it reports how fast
## it was falling. The fastest fall over the last few ticks counts, because on
## the tick of impact `move_and_slide` has already zeroed the vertical speed.
## Plain class (see docs/design/vitals.md, "Death and respawn stub").

## Ticks of fall speed remembered.
const WINDOW := 6

var _speeds: Array[float] = []
var _was_air := false


## One tick. Returns the downward impact speed (m/s) when the dragon has just
## landed on the ground, else 0. Landing in water is not an impact.
func observe(mode: int, vertical_speed: float) -> float:
	_speeds.append(maxf(-vertical_speed, 0.0))
	if _speeds.size() > WINDOW:
		_speeds.pop_front()
	var impact := 0.0
	if _was_air and mode == DragonMode.GROUND:
		impact = _speeds.max()
	_was_air = mode == DragonMode.AIR
	return impact


## Forget everything (teleport, respawn).
func clear() -> void:
	_speeds.clear()
	_was_air = false

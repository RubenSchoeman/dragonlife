class_name StateBuffer
extends RefCounted
## Recent states of one remote dragon, each stamped with a local tick number.
## `sample(t)` gives the state at tick `t` (normally a little in the past):
## interpolated between the two stamps around it, or carried on along the
## last velocity for a short while when newer states are late.

const CAPACITY := 32
## Longest time (ticks) a late dragon is carried on along its velocity.
const MAX_EXTRAPOLATE_TICKS := 15.0

var ticks_per_second := 60.0
var _ticks: Array[float] = []
var _states: Array[DragonState] = []


func _init(p_ticks_per_second: float = 60.0) -> void:
	ticks_per_second = p_ticks_per_second


func size() -> int:
	return _states.size()


func clear() -> void:
	_ticks.clear()
	_states.clear()


## Newest stamp, or -INF when empty.
func newest_tick() -> float:
	return _ticks[-1] if not _ticks.is_empty() else -INF


## Adds a state; one not newer than the newest stored state is ignored.
func push(tick: float, state: DragonState) -> void:
	if not _ticks.is_empty() and tick <= _ticks[-1]:
		return
	_ticks.append(tick)
	_states.append(state)
	if _states.size() > CAPACITY:
		_ticks.pop_front()
		_states.pop_front()


## State at tick `t`; null when empty.
func sample(t: float) -> DragonState:
	if _states.is_empty():
		return null
	if t <= _ticks[0]:
		return _states[0].duplicate_state()
	var last := _states.size() - 1
	if t >= _ticks[last]:
		var s := _states[last].duplicate_state()
		var ahead := minf(t - _ticks[last], MAX_EXTRAPOLATE_TICKS) / ticks_per_second
		s.position += s.velocity * ahead
		return s
	# Newest pairs are the likely ones; search from the end.
	var i := last - 1
	while i > 0 and _ticks[i] > t:
		i -= 1
	var span := _ticks[i + 1] - _ticks[i]
	return DragonState.interpolate(_states[i], _states[i + 1], (t - _ticks[i]) / span)


## Forgets states older than tick `t`, keeping one so `t` can still be sampled.
func drop_before(t: float) -> void:
	while _ticks.size() > 2 and _ticks[1] <= t:
		_ticks.pop_front()
		_states.pop_front()

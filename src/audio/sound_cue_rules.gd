class_name SoundCueRules
extends RefCounted
## Who hears a sound the server cues (Session.cue), and how often one may
## be cued. Plain rules; Session sends, SoundCues plays. See
## docs/design/polish.md "Where sounds come from".

## Extra reach (ratio) for the listener: the camera sits behind and above
## the dragon the server knows the position of.
const LISTENER_SLACK := 1.1

## Per-key time of the last cue (`allow`).
var _last := {}


## Metres sound `def` carries from a source of `size` (as DragonSounds:
## bigger carries further, within half to twice).
static func reach(def: SoundDef, size: float = 1.0) -> float:
	return def.max_distance * clampf(sqrt(maxf(size, 0.0)), 0.5, 2.0)


## Pitch of a play of `def` from a source of `size` (before jitter):
## bigger is lower when the sound follows size.
static func pitch(def: SoundDef, size: float = 1.0) -> float:
	if not def.size_pitch:
		return 1.0
	return clampf(1.0 / sqrt(maxf(size, 0.1)), 0.25, 4.0)


## Whether a listener at `listener` hears a sound at `at` carrying `reach` m.
static func hears(at: Vector3, listener: Vector3, p_reach: float) -> bool:
	return at.distance_to(listener) <= p_reach * LISTENER_SLACK


## The keys of `listeners` (peer -> Vector3) within earshot of `at`,
## leaving out `except` (0 = nobody).
static func hearers(at: Vector3, p_reach: float, listeners: Dictionary, except: int = 0) -> Array[int]:
	var out: Array[int] = []
	for peer: int in listeners:
		if peer != except and hears(at, listeners[peer], p_reach):
			out.append(peer)
	return out


## True (and remembers `now`) when `key` was not let through in the last
## `every` seconds: keeps a burning animal from crying every tick.
func allow(key: Variant, now: float, every: float) -> bool:
	if _last.has(key) and now - float(_last[key]) < every:
		return false
	_last[key] = now
	return true


## Forgets keys not let through for `older_than` seconds (kept small).
func prune(now: float, older_than: float = 10.0) -> void:
	for key: Variant in _last.keys():
		if now - float(_last[key]) > older_than:
			_last.erase(key)

class_name StatusRow
extends RefCounted
## The HUD's status chips (plain): which statuses are on, in a fixed order,
## each with its ring (time left out of the time it had when it began or was
## last topped up) and its text. Fed each frame by the Hud with what it read.
## See docs/design/rpg_hud.md, "The status row".

const BURNING := &"burning"
const FROZEN := &"frozen"
const WET := &"wet"
const SLOWED := &"slowed"
const CARRYING := &"carrying"
const EXHAUSTED := &"exhausted"
const HUNTING := &"hunting"
const DOWN := &"down"
const ORDER: Array[StringName] = [DOWN, BURNING, FROZEN, WET, SLOWED, CARRYING, EXHAUSTED, HUNTING]
const LABELS := {
	BURNING: "Burning", FROZEN: "Frozen", WET: "Wet", SLOWED: "Slowed",
	CARRYING: "Carrying", EXHAUSTED: "Exhausted", HUNTING: "Hunting", DOWN: "Knocked down",
}

## id -> the most seconds it had since it came on.
var _peak := {}


## The chips for `state`: id -> seconds left (a timed status; INF = on
## with no timer; 0 or missing = off), or for CARRYING the load share
## (0..1; below 0 = off), for EXHAUSTED the recovery so far (0..1; below 0
## = off). HUNTING may come with `hunt_wait` (seconds until the sense may
## start again): a dim chip while it charges. Returns [{id, ring (0..1:
## the share of the ring drawn), text, dim}].
func update(state: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: StringName in ORDER:
		var chip := _chip(id, state)
		if chip.is_empty():
			_peak.erase(id)
			if id == HUNTING:
				_peak.erase(&"hunt_wait")
		else:
			out.append(chip)
	return out


func _chip(id: StringName, state: Dictionary) -> Dictionary:
	match id:
		CARRYING:
			var load: float = state.get(CARRYING, -1.0)
			if load < 0.0:
				return {}
			return {"id": id, "ring": clampf(load, 0.0, 1.0), "text": "%d%%" % roundi(load * 100.0), "dim": false}
		EXHAUSTED:
			var got: float = state.get(EXHAUSTED, -1.0)
			if got < 0.0:
				return {}
			return {"id": id, "ring": clampf(got, 0.0, 1.0), "text": "", "dim": false}
		HUNTING:
			var on: float = state.get(HUNTING, 0.0)
			if on <= 0.0:
				var wait: float = state.get(&"hunt_wait", 0.0)
				if wait <= 0.0:
					return {}
				return _timed(&"hunt_wait", wait, true, HUNTING)
			_peak.erase(&"hunt_wait")
			return _timed(id, on, false)
	var left: float = state.get(id, 0.0)
	if left <= 0.0:
		return {}
	return _timed(id, left, false)


## A chip with a ring of `left` out of its peak; `peak_key` names the peak
## (the hunt sense's wait keeps its own), `shown` the chip's id.
func _timed(peak_key: StringName, left: float, dim: bool, shown: StringName = &"") -> Dictionary:
	var id := shown if shown != &"" else peak_key
	if peak_key != id:
		_peak.erase(id)  # the hunt chip switched from on to waiting
	if is_inf(left):
		_peak.erase(peak_key)
		return {"id": id, "ring": 1.0, "text": "", "dim": dim}
	var peak: float = maxf(_peak.get(peak_key, 0.0), left)
	_peak[peak_key] = peak
	return {"id": id, "ring": left / peak, "text": "%ds" % ceili(left), "dim": dim}

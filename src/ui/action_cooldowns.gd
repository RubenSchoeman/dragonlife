class_name ActionCooldowns
extends RefCounted
## The HUD's cooldown sweeps for the action bar, predicted on the owner's
## machine (plain): a press starts a slot's sweep only when it is not still
## cooling (the server's ready-tick rule), for the def's cooldown. Nothing is
## networked. See docs/design/rpg_hud.md, "The action bar".

const BITE := 0
const CLAW := 1
const ABILITY := 2
const TAIL := 3
const GUST := 4
const COUNT := 5

var _left := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
var _total := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])


## A press of `slot` with a cooldown of `seconds`. False (and nothing
## changes) while the slot is still cooling.
func press(slot: int, seconds: float) -> bool:
	if _left[slot] > 0.0 or seconds <= 0.0:
		return false
	_left[slot] = seconds
	_total[slot] = seconds
	return true


func step(dt: float) -> void:
	for i in COUNT:
		if _left[i] > 0.0:
			_left[i] = maxf(_left[i] - dt, 0.0)


## Seconds until `slot` is ready (0 = ready).
func left(slot: int) -> float:
	return _left[slot]


## Share of the cooldown still to go: 1 just pressed, 0 ready.
func fraction(slot: int) -> float:
	return _left[slot] / _total[slot] if _total[slot] > 0.0 else 0.0


func clear() -> void:
	for i in COUNT:
		_left[i] = 0.0

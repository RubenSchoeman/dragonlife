class_name StrikeTurn
extends RefCounted
## How an NPC dragon strikes at another dragon: claw and teeth in turn,
## with a pause between two strikes (a player's fastest is a strike every
## 0.25 s). Plain; WildBrain and MotherBrain each hold one.
## See docs/design/npc_dragons.md, "Aggression by size".

## Seconds between two strikes.
const PAUSE := 1.2

## This tick: strike with the claw; bite.
var claw := false
var bite := false

var _wait := 0.0
var _bite_next := false


## Every tick, before `pick`: nothing is struck yet, the pause runs down.
func tick(delta: float) -> void:
	claw = false
	bite = false
	_wait = maxf(_wait - delta, 0.0)


## Picks this tick's strike, if the pause is over: `can_claw`, `can_bite`
## say which is ready and would reach.
func pick(can_claw: bool, can_bite: bool) -> void:
	if _wait > 0.0:
		return
	bite = can_bite and (_bite_next or not can_claw)
	claw = can_claw and not bite
	if claw or bite:
		_wait = PAUSE
		_bite_next = claw

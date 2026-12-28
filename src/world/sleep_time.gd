class_name SleepTime
extends RefCounted
## Time runs ×SPEED while every player is a sleeping dragon (owner's choice,
## multiplayer too: docs/design/gecko_climb.md, "Time ×8"); otherwise at the
## time menu's speed (singleplayer) or 1. Only the clock: day and night,
## weather, growth. A human player cannot sleep, so a game with one never
## speeds up. Plain rules.

const SPEED := 8.0


## The clock's speed with `sleeping` of `players` asleep; `menu`: the time
## menu's speed (1 where it is not allowed).
static func speed(sleeping: int, players: int, menu: float) -> float:
	if players > 0 and sleeping >= players:
		return SPEED
	return menu

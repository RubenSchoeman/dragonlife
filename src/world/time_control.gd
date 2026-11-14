class_name TimeControl
extends RefCounted
## The time menu's state (singleplayer only): paused or not, and how fast
## in-game time runs (1, 2, 4 or 8 times). Plain class; Session applies it
## (pause stops the whole game, the speed goes to WorldClock.speed).
## See docs/design/world.md, "Time menu".

const SPEEDS: Array[float] = [1.0, 2.0, 4.0, 8.0]

var paused := false
var speed := 1.0


## Only a game with no one else in it may be paused or sped up: in a shared
## game one player would change time for everyone.
static func allowed(mode: NetConfig.Mode) -> bool:
	return mode == NetConfig.Mode.SINGLEPLAYER


## Plays at `x` times (the nearest allowed speed); unpauses.
func play(x: float = 1.0) -> void:
	var best := SPEEDS[0]
	for s in SPEEDS:
		if absf(s - x) < absf(best - x):
			best = s
	speed = best
	paused = false


func pause() -> void:
	paused = true


func toggle_pause() -> void:
	paused = not paused


## One step faster (stays at the top); unpauses.
func faster() -> void:
	play(SPEEDS[mini(SPEEDS.find(speed) + 1, SPEEDS.size() - 1)])


## One step slower (stays at 1); unpauses.
func slower() -> void:
	play(SPEEDS[maxi(SPEEDS.find(speed) - 1, 0)])


## "Paused", "x1", "x4".
func label() -> String:
	return "Paused" if paused else "x%d" % int(speed)


## Applies a console word: pause, play, faster, slower or a number.
## Returns false if the word means nothing.
func apply_word(word: String) -> bool:
	match word:
		"pause":
			pause()
		"play":
			play(1.0)
		"faster":
			faster()
		"slower":
			slower()
		_:
			if not word.is_valid_float():
				return false
			play(word.to_float())
	return true

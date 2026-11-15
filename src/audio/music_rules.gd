class_name MusicRules
extends RefCounted
## The numbers of the generative score: its three moods (a pentatonic scale,
## a root, a pace and how busy each instrument is), which mood fits the
## moment (day, night, danger), the random walk the melody takes, and how
## long pieces and the quiet between them last. Plain rules, unit-tested.
## See docs/design/polish.md "Music".

const DAY := &"day"
const NIGHT := &"night"
const DANGER := &"danger"

## Instruments (SoundDefs on the Music bus). Every note recipe is written at
## C (261 Hz; the drone two octaves down) and played at another pitch by
## `pitch(semitones)`.
const DRONE := &"music_drone"
const PAD := &"music_pad"
const PLUCK := &"music_pluck"
const BELL := &"music_bell"

## scale: semitones of one octave. root: semitones from C. step: seconds
## per beat. melody: the melody's instrument; note_chance: share of beats
## with a melody note; pad_chance: share of phrases opening on a pad chord;
## pulse: every this many beats a low root note on the pluck (0 = none);
## loudness: 0..1 of the whole mood; drone: the drone's level 0..1;
## low/span: the melody's lowest degree and how many degrees it may climb.
const MOODS := {
	DAY: {"scale": [0, 2, 4, 7, 9], "root": 2, "step": 0.9, "melody": PLUCK, "note_chance": 0.55,
			"pad_chance": 0.8, "pulse": 0, "loudness": 0.8, "drone": 0.5, "low": 0, "span": 8},
	NIGHT: {"scale": [0, 3, 5, 7, 10], "root": -3, "step": 1.6, "melody": BELL, "note_chance": 0.35,
			"pad_chance": 1.0, "pulse": 0, "loudness": 0.6, "drone": 0.6, "low": 0, "span": 8},
	DANGER: {"scale": [0, 1, 5, 7, 8], "root": -8, "step": 0.45, "melody": PLUCK, "note_chance": 0.5,
			"pad_chance": 0.5, "pulse": 2, "loudness": 1.0, "drone": 0.9, "low": 0, "span": 7},
}
## Beats in a phrase; its last beat goes home to the root.
const PHRASE := 8

## Under this share of health the dragon is in danger.
const LOW_HEALTH := 0.3
## Seconds danger lasts after being hurt, or after a wild dragon's growl.
const HURT_HOLD := 12.0
const GROWL_HOLD := 12.0
## Health lost at once that counts as being hurt (regen and drain do not).
const HURT_MIN := 1.0
## A danger level from which the danger mode plays.
const DANGER_AT := 0.5
## Under this daylight it is night music.
const NIGHT_BELOW := 0.3

## A piece lasts this long (s), then the music is quiet for a gap.
const PIECE_MIN := 70.0
const PIECE_MAX := 140.0
const GAP_MIN := 45.0
const GAP_MAX := 150.0
## The quiet before the first piece of a game, and after a danger piece.
const FIRST_GAP := 8.0
const AFTER_DANGER_GAP := 25.0
## Seconds danger music plays on after the danger has passed.
const DANGER_OUTRO := 8.0
## dB of the whole score at loudness 1 (under the effects).
const MUSIC_DB := -10.0
## Loudness 0 is this many dB under loudness 1.
const QUIET_DB := 24.0


static func mood_def(mood: StringName) -> Dictionary:
	return MOODS.get(mood, MOODS[DAY])


## How much danger the listener's dragon is in (0..1): low health, hurt a
## moment ago, or a wild dragon warning it. A dead dragon is past danger.
static func danger(health_fraction: float, since_hurt: float, since_growl: float, dead: bool = false) -> float:
	if dead:
		return 0.0
	var d := 0.0
	if health_fraction < LOW_HEALTH:
		d = 1.0 - 0.5 * health_fraction / LOW_HEALTH  # 1 at none, 0.5 at the line
	if since_hurt < HURT_HOLD:
		d = maxf(d, 1.0)
	if since_growl < GROWL_HOLD:
		d = maxf(d, 0.8)
	return d


## The mood for this moment.
static func mood_for(daylight: float, danger_level: float) -> StringName:
	if danger_level >= DANGER_AT:
		return DANGER
	return NIGHT if daylight < NIGHT_BELOW else DAY


## Semitones from C of scale degree `degree` (0 is the root; a degree past
## the scale's length is an octave up).
static func semitone(mood: StringName, degree: int) -> int:
	var m := mood_def(mood)
	var scale: Array = m["scale"]
	var n := scale.size()
	return int(m["root"]) + int(scale[posmod(degree, n)]) + 12 * floori(float(degree) / n)


## The degree of the next melody note: a small step up or down (now and then
## a leap of two, or the same note), kept within low..low+span-1.
static func walk(mood: StringName, degree: int, r: float) -> int:
	var m := mood_def(mood)
	var low := int(m["low"])
	var high := low + int(m["span"]) - 1
	var step := 0
	if r < 0.35:
		step = -1
	elif r < 0.7:
		step = 1
	elif r < 0.8:
		step = -2
	elif r < 0.9:
		step = 2
	var next := degree + step
	if next < low:
		next = low + (low - next)
	if next > high:
		next = high - (next - high)
	return clampi(next, low, high)


## The root degree nearest to `degree` (a phrase ends at home).
static func home(mood: StringName, degree: int) -> int:
	var m := mood_def(mood)
	var n: int = (m["scale"] as Array).size()
	var below := floori(float(degree) / n) * n
	var target := below if degree - below <= below + n - degree else below + n
	var low := int(m["low"])
	var high := low + int(m["span"]) - 1
	if target < low:
		target += n
	if target > high:
		target -= n
	return target


## Playback pitch of a note `semitones` above C.
static func pitch(semitones: float) -> float:
	return pow(2.0, semitones / 12.0)


static func piece_seconds(r: float) -> float:
	return lerpf(PIECE_MIN, PIECE_MAX, clampf(r, 0.0, 1.0))


static func gap_seconds(r: float, after_danger: bool = false) -> float:
	if after_danger:
		return AFTER_DANGER_GAP
	return lerpf(GAP_MIN, GAP_MAX, clampf(r, 0.0, 1.0))


## Volume (dB) of a note or the drone at `loudness` 0..1 in `mood`.
static func note_db(mood: StringName, loudness: float, recipe_db: float = 0.0) -> float:
	var l := clampf(loudness * float(mood_def(mood)["loudness"]), 0.0, 1.0)
	if l <= 0.0:
		return -80.0
	return MUSIC_DB + recipe_db - (1.0 - l) * QUIET_DB


## Semitones from C the drone plays at in `mood` (its root, kept within
## half an octave of C so it never sinks out of hearing).
static func drone_semitone(mood: StringName) -> int:
	return wrapi(int(mood_def(mood)["root"]) + 6, 0, 12) - 6

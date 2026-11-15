class_name MusicComposer
extends RefCounted
## Writes the score one beat at a time: a melody that walks the mood's
## pentatonic scale at random (seeded, so a seed gives the same tune), a pad
## chord opening most phrases, a low pulse in danger, and every phrase
## ending at home on the root. Plain: it only says which notes sound; the
## Music node plays them. See docs/design/polish.md "Music".

var rng := RandomNumberGenerator.new()
## Melody degree now (MusicRules.semitone).
var degree := 0
## Beats written in this piece.
var beat := 0


func _init(p_seed: int = 0) -> void:
	rng.seed = p_seed


## Starts a new piece (the beat count; the melody carries on from where it
## was).
func restart(p_seed: int) -> void:
	rng.seed = p_seed
	beat = 0
	degree = 0


## The notes of the next beat in `mood`: an Array of {sound, semitones,
## loudness}.
func next_beat(mood: StringName) -> Array:
	var m := MusicRules.mood_def(mood)
	var notes := []
	var in_phrase := beat % MusicRules.PHRASE
	degree = clampi(degree, int(m["low"]), int(m["low"]) + int(m["span"]) - 1)
	if in_phrase == 0 and rng.randf() < float(m["pad_chance"]):
		# A chord an octave under the melody: the root and its fifth (and
		# now and then the third degree).
		var n: int = (m["scale"] as Array).size()
		notes.append(_note(MusicRules.PAD, MusicRules.semitone(mood, -n), 0.7))
		notes.append(_note(MusicRules.PAD, MusicRules.semitone(mood, 3 - n), 0.55))
		if rng.randf() < 0.4:
			notes.append(_note(MusicRules.PAD, MusicRules.semitone(mood, 2 - n), 0.45))
	var pulse := int(m["pulse"])
	if pulse > 0 and beat % pulse == 0:
		var n2: int = (m["scale"] as Array).size()
		notes.append(_note(MusicRules.PLUCK, MusicRules.semitone(mood, -n2), 0.65 if in_phrase == 0 else 0.45))
	var last := in_phrase == MusicRules.PHRASE - 1
	if last or rng.randf() < float(m["note_chance"]):
		degree = MusicRules.home(mood, degree) if last else MusicRules.walk(mood, degree, rng.randf())
		var loud := 0.55 + 0.35 * rng.randf()
		if in_phrase == 0 or last:
			loud = maxf(loud, 0.8)  # the phrase's first and last notes lean
		notes.append(_note(StringName(m["melody"]), MusicRules.semitone(mood, degree), loud))
	beat += 1
	return notes


static func _note(sound: StringName, semitones: int, loudness: float) -> Dictionary:
	return {"sound": sound, "semitones": semitones, "loudness": loudness}

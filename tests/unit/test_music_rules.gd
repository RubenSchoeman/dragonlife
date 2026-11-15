extends GutTest
## MusicRules and MusicComposer: moods by daylight and danger, the scale and
## its random walk, phrases ending at home, a seed giving the same tune; and
## the instruments' recipes.


func test_danger_from_health_hurt_and_growl() -> void:
	assert_eq(MusicRules.danger(1.0, INF, INF), 0.0, "healthy and left alone: none")
	assert_gt(MusicRules.danger(0.1, INF, INF), MusicRules.DANGER_AT, "low health")
	assert_lt(MusicRules.danger(0.5, INF, INF), MusicRules.DANGER_AT, "half health is not danger")
	assert_eq(MusicRules.danger(1.0, 2.0, INF), 1.0, "hurt a moment ago")
	assert_eq(MusicRules.danger(1.0, MusicRules.HURT_HOLD + 1.0, INF), 0.0, "hurt long ago")
	assert_gt(MusicRules.danger(1.0, INF, 3.0), MusicRules.DANGER_AT, "a growl near")
	assert_eq(MusicRules.danger(0.0, 0.0, 0.0, true), 0.0, "the dead are past danger")


func test_mood_by_daylight_and_danger() -> void:
	assert_eq(MusicRules.mood_for(1.0, 0.0), MusicRules.DAY)
	assert_eq(MusicRules.mood_for(0.0, 0.0), MusicRules.NIGHT)
	assert_eq(MusicRules.mood_for(1.0, 1.0), MusicRules.DANGER, "danger by day")
	assert_eq(MusicRules.mood_for(0.0, 1.0), MusicRules.DANGER, "and by night")
	var night := MusicRules.mood_def(MusicRules.NIGHT)
	var day := MusicRules.mood_def(MusicRules.DAY)
	var danger := MusicRules.mood_def(MusicRules.DANGER)
	assert_gt(float(night["step"]), float(day["step"]), "night is slower")
	assert_lt(float(night["note_chance"]), float(day["note_chance"]), "and sparser")
	assert_lt(float(danger["step"]), float(day["step"]), "danger is faster")
	assert_ne(danger["scale"], day["scale"], "danger is another mode")


func test_scale_degrees() -> void:
	# Day: D major pentatonic.
	assert_eq(MusicRules.semitone(MusicRules.DAY, 0), 2, "the root")
	assert_eq(MusicRules.semitone(MusicRules.DAY, 3), 9, "the fifth")
	assert_eq(MusicRules.semitone(MusicRules.DAY, 5), 14, "an octave up")
	assert_eq(MusicRules.semitone(MusicRules.DAY, -5), -10, "an octave down")
	assert_almost_eq(MusicRules.pitch(12), 2.0, 0.0001)
	assert_almost_eq(MusicRules.pitch(-12), 0.5, 0.0001)
	for mood: StringName in MusicRules.MOODS:
		var d := MusicRules.drone_semitone(mood)
		assert_true(d >= -6 and d < 6, "%s drone near C" % mood)
		assert_eq(posmod(d - int(MusicRules.mood_def(mood)["root"]), 12), 0, "%s drone on its root" % mood)


func test_walk_stays_in_range_and_moves_by_steps() -> void:
	for mood: StringName in MusicRules.MOODS:
		var m := MusicRules.mood_def(mood)
		var low := int(m["low"])
		var high := low + int(m["span"]) - 1
		var deg := low
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for i in 500:
			var next := MusicRules.walk(mood, deg, rng.randf())
			assert_true(next >= low and next <= high, "%s in range" % mood)
			assert_true(absi(next - deg) <= 2, "%s steps of at most two" % mood)
			deg = next
		# Every playable note is within the instruments' pitch range.
		assert_true(MusicRules.pitch(MusicRules.semitone(mood, high)) <= 4.0, "%s top note playable" % mood)
		assert_true(MusicRules.pitch(MusicRules.semitone(mood, low - 5)) >= 0.25, "%s pad playable" % mood)
	assert_eq(MusicRules.walk(MusicRules.DAY, 0, 0.1), 1, "a step down from the bottom bounces up")


func test_home_is_a_root() -> void:
	for deg in 8:
		var h := MusicRules.home(MusicRules.DAY, deg)
		assert_eq(posmod(h, 5), 0, "degree %d goes home to a root" % deg)
		assert_true(h >= 0 and h <= 7)
	assert_eq(MusicRules.home(MusicRules.DAY, 1), 0)
	assert_eq(MusicRules.home(MusicRules.DAY, 4), 5)


func test_pieces_and_gaps() -> void:
	assert_eq(MusicRules.piece_seconds(0.0), MusicRules.PIECE_MIN)
	assert_eq(MusicRules.piece_seconds(1.0), MusicRules.PIECE_MAX)
	assert_true(MusicRules.gap_seconds(0.0) >= 30.0, "quiet stretches are long")
	assert_lt(MusicRules.gap_seconds(1.0, true), MusicRules.GAP_MIN, "shorter after danger")
	assert_lt(MusicRules.note_db(MusicRules.DAY, 0.2), MusicRules.note_db(MusicRules.DAY, 1.0))
	assert_lt(MusicRules.note_db(MusicRules.NIGHT, 1.0), MusicRules.note_db(MusicRules.DANGER, 1.0), "night is softer")
	assert_eq(MusicRules.note_db(MusicRules.DAY, 0.0), -80.0)


func _notes(seed_value: int, mood: StringName, beats: int) -> Array:
	var c := MusicComposer.new(seed_value)
	var out := []
	for i in beats:
		out.append(c.next_beat(mood))
	return out


func test_composer_is_seeded() -> void:
	assert_eq(_notes(5, MusicRules.DAY, 32), _notes(5, MusicRules.DAY, 32), "a seed gives the same tune")
	assert_ne(_notes(5, MusicRules.DAY, 32), _notes(6, MusicRules.DAY, 32), "another seed another")


func test_composer_notes_are_in_the_mood() -> void:
	for mood: StringName in MusicRules.MOODS:
		var m := MusicRules.mood_def(mood)
		var scale: Array = m["scale"]
		var beats := _notes(11, mood, 64)
		var melody := 0
		for i in beats.size():
			var phrase_end := i % MusicRules.PHRASE == MusicRules.PHRASE - 1
			var ended_home := false
			for note: Dictionary in beats[i]:
				var st := int(note["semitones"]) - int(m["root"])
				assert_true(scale.has(posmod(st, 12)), "%s note %d is in the scale" % [mood, note["semitones"]])
				assert_true(SoundDef.exists(note["sound"]), "%s plays a known instrument" % mood)
				assert_true(float(note["loudness"]) > 0.0 and float(note["loudness"]) <= 1.0)
				# The melody (the pulse and the pads sound an octave under it).
				if note["sound"] == m["melody"] and st >= 0:
					melody += 1
					if phrase_end and posmod(st, 12) == 0:
						ended_home = true
			if phrase_end:
				assert_true(ended_home, "%s phrase %d ends at home" % [mood, i / MusicRules.PHRASE])
		assert_gt(melody, 10, "%s has a melody" % mood)
	var pads := 0
	for beat: Array in _notes(3, MusicRules.NIGHT, 32):
		for note: Dictionary in beat:
			pads += 1 if note["sound"] == MusicRules.PAD else 0
	assert_gt(pads, 4, "night phrases open on pad chords")


func test_instruments() -> void:
	for id: StringName in Music.sound_ids():
		var def := SoundDef.load_by_id(id)
		assert_not_null(def, "%s exists" % id)
		if def == null:
			continue
		assert_eq(def.problems(), PackedStringArray(), "%s is a good recipe" % id)
		assert_eq(def.bus, &"Music", "%s plays on Music" % id)
		assert_false(def.size_pitch, "%s is not pitched by size" % id)
		assert_eq(def.pitch_jitter, 0.0, "%s is in tune" % id)
	assert_true(SoundDef.load_by_id(MusicRules.DRONE).loop, "the drone loops")
	# The drone repeats whole cycles, so the loop has no seam.
	var drone := SoundDef.load_by_id(MusicRules.DRONE)
	for i in drone.layers.size():
		var cycles := float(drone.layer(i)["freq"]) * drone.length
		assert_almost_eq(cycles, roundf(cycles), 0.01, "drone layer %d loops on whole cycles" % i)
	# A pluck is in tune: its strongest pitch near 261 Hz (zero crossings).
	var s := SoundSynth.render(SoundDef.load_by_id(MusicRules.PLUCK))
	var crossings := 0
	var n := int(0.5 * SoundSynth.MIX_RATE)
	for i in range(1, n):
		if s[i - 1] < 0.0 and s[i] >= 0.0:
			crossings += 1
	assert_almost_eq(float(crossings) / 0.5, 261.0, 15.0, "the pluck sounds C")

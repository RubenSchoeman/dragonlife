extends Scenario
## Phase 13 task 4: the score. A headless run has none until asked; the
## instruments bake on worker threads and play on the Music bus. The first
## piece waits for a quiet stretch; a day piece walks D major pentatonic over
## a drone, a night piece is slower in A minor pentatonic; being hurt, a
## growl near or low health break into the danger mode at once, which ends
## soon after the danger passes, and then the music is quiet.

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 150.0


## Pitch classes (0..11) of the melody notes played since `from` in history.
func _melody_classes(music: Music, from: int, mood: StringName) -> Dictionary:
	var out := {}
	var root := int(MusicRules.mood_def(mood)["root"])
	for i in range(from, music.history.size()):
		var h: Dictionary = music.history[i]
		if h["mood"] == mood:
			out[posmod(int(h["semitones"]) - root, 12)] = true
	return out


func _in_scale(classes: Dictionary, mood: StringName) -> bool:
	var scale: Array = MusicRules.mood_def(mood)["scale"]
	for c: int in classes:
		if not scale.has(c):
			return false
	return not classes.is_empty()


func run() -> void:
	var m := main()
	check(await wait_for_landing(), "The dragon lands")
	check(m.music == null, "A run without a screen has no music of its own")
	DebugConsole.execute("timescale 0")
	DebugConsole.execute("time 12")
	var music := m.ensure_music()
	check(music != null and music.get_parent() == m, "The music is a child of Main")
	check(m.ensure_music() == music, "Only one")
	check(music.dragon == m.dragon and music.cues == m.session.cues, "It listens to the player's dragon and the cues it hears")
	var waited := 0
	while not music.is_ready() and waited < 600:
		await wait_frames(1)
		waited += 1
	note("instrument_bake_frames", waited)
	check(music.is_ready(), "The instruments are baked on worker threads")
	check(AudioServer.get_bus_index(&"Music") >= 0, "The Music bus exists")
	var drone := music.get_node("Drone") as AudioStreamPlayer
	check(drone.bus == &"Music" and drone.playing and (drone.stream as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD,
			"The drone is a looping stream on Music")
	for i in Music.VOICES:
		check((music.get_node("Voice%d" % i) as AudioStreamPlayer).bus == &"Music", "Voice %d plays on Music" % i)

	# The game begins quietly.
	await wait_seconds(1.0)
	check(music.state == Music.QUIET and music.notes_played() == 0, "Quiet at first (%s)" % music.describe())
	check(music.mood == MusicRules.DAY, "Noon is day music")
	note("first_gap_left", music.gap_left)
	await wait_seconds(MusicRules.FIRST_GAP + 1.0)
	check(music.state == Music.PLAYING and music.pieces == 1, "The first piece begins after a short quiet (%s)" % music.describe())

	# A day piece.
	var from := music.history.size()
	await wait_seconds(8.0)
	note("day", music.describe())
	var day_notes := music.history.size() - from
	check(day_notes >= 4, "Notes are played (%d in 8 s)" % day_notes)
	check(_in_scale(_melody_classes(music, from, MusicRules.DAY), MusicRules.DAY),
			"Day notes are in D major pentatonic (%s)" % [str(_melody_classes(music, from, MusicRules.DAY).keys())])
	check(music.drone_level > 0.3, "The drone sounds under it (%.2f)" % music.drone_level)
	check(music.played.has(MusicRules.PLUCK), "The day's melody is on the pluck")
	var playing := 0
	for i in Music.VOICES:
		playing += 1 if (music.get_node("Voice%d" % i) as AudioStreamPlayer).playing else 0
	check(playing > 0, "Voices are sounding")

	# Night: slower, another scale, bells.
	DebugConsole.execute("time 0")
	await wait_seconds(1.0)
	check(music.mood == MusicRules.NIGHT, "Midnight is night music (%s)" % music.mood)
	from = music.history.size()
	await wait_seconds(10.0)
	note("night", music.describe())
	var night_notes := music.history.size() - from
	check(_in_scale(_melody_classes(music, from, MusicRules.NIGHT), MusicRules.NIGHT),
			"Night notes are in A minor pentatonic (%s)" % [str(_melody_classes(music, from, MusicRules.NIGHT).keys())])
	check(music.played.has(MusicRules.BELL), "The night's melody is on the bell")
	check(night_notes > 0 and float(night_notes) / 10.0 < float(day_notes) / 8.0 * 1.2,
			"Night is calmer (%.2f notes/s against %.2f by day)" % [night_notes / 10.0, day_notes / 8.0])

	# Danger: hurt.
	DebugConsole.execute("time 12")
	DebugConsole.execute("music stop")
	check(music.state == Music.QUIET, "Stopped: quiet")
	await wait_seconds(1.0)
	var quiet_from := music.notes_played()
	await wait_seconds(2.0)
	check(music.notes_played() == quiet_from, "Nothing plays in a quiet stretch")
	DebugConsole.execute("hurt 10")
	await wait_seconds(2.0)
	check(music.mood == MusicRules.DANGER, "Hurt: danger (%s, danger %.1f)" % [music.mood, music.danger])
	check(music.state == Music.PLAYING, "Danger breaks the quiet at once")
	from = music.history.size()
	await wait_seconds(5.0)
	note("danger", music.describe())
	var danger_notes := music.history.size() - from
	check(_in_scale(_melody_classes(music, from, MusicRules.DANGER), MusicRules.DANGER),
			"Danger notes are in its own mode (%s)" % [str(_melody_classes(music, from, MusicRules.DANGER).keys())])
	check(float(danger_notes) / 5.0 > float(day_notes) / 8.0, "Danger is busier (%.1f notes/s)" % (danger_notes / 5.0))

	# The danger passes: the piece ends soon after and quiet follows.
	DebugConsole.execute("setvital health 100")
	var t := 0.0
	while music.state == Music.PLAYING and t < MusicRules.HURT_HOLD + MusicRules.DANGER_OUTRO + 5.0:
		await wait_seconds(0.5)
		t += 0.5
	note("danger_ended_after", t)
	check(music.state == Music.QUIET, "The danger piece ends after the danger (%.1f s)" % t)
	check(music.gap_left <= MusicRules.AFTER_DANGER_GAP, "A shorter quiet follows (%.0f s)" % music.gap_left)
	await wait_seconds(3.0)
	check(music.drone_level < 0.15, "The drone fades out (%.2f)" % music.drone_level)

	# A wild dragon's growl heard near, and low health.
	m.session.cues.play_at(&"growl", m.dragon.global_position + Vector3(10.0, 0.0, 0.0))
	await wait_seconds(1.0)
	check(music.mood == MusicRules.DANGER, "A growl near: danger (%.1f)" % music.danger)
	DebugConsole.execute("music stop")
	await wait_seconds(MusicRules.GROWL_HOLD + 1.0)
	check(music.mood == MusicRules.DAY, "The growl's danger passes")
	DebugConsole.execute("setvital health 15")
	await wait_seconds(MusicRules.HURT_HOLD + 1.0)
	check(music.mood == MusicRules.DANGER, "Low health: danger (%.1f)" % music.danger)
	DebugConsole.execute("setvital health 100")
	await wait_seconds(1.0)

	# The console.
	check(DebugConsole.execute("music").begins_with(music.state), "`music` says what it is doing")
	DebugConsole.execute("music mood night")
	await wait_seconds(0.5)
	check(music.mood == MusicRules.NIGHT, "`music mood night` forces the mood")
	DebugConsole.execute("music mood auto")
	DebugConsole.execute("music play")
	check(music.state == Music.PLAYING, "`music play` begins a piece")
	check(music.pieces >= 4, "Each piece is counted (%d)" % music.pieces)
	DebugConsole.execute("timescale 1")

extends Scenario
## Phase 13 task 3: the world's background sound round the listener (the
## camera). A forest at noon: a little wind, birds, no water; the same at
## midnight: crickets and owls; on the sea: surf; flying fast and high: a
## loud, higher rush of air; in a cave: wind, water and birds gone, every sound
## echoes, sounds from outside are not heard (play-test 2026-11-15).
## Nothing of it is networked; a headless run has none until asked.
const TAGS := ["world"]


func timeout_seconds() -> float:
	return 150.0


## Waits `seconds` with the camera kept at `at` (moving it there first).
func _hold(cam: Node3D, at: Vector3, seconds: float) -> void:
	cam.global_position = at
	await wait_seconds(seconds)


func _level(amb: Ambience, id: StringName) -> float:
	return float(amb.levels[id])


func _count(amb: Ambience, ids: Dictionary) -> int:
	var n := 0
	for id: Variant in ids:
		n += int(amb.played.get(StringName(str(id)), 0))
	return n


## A natural cave near `around`: a point of air well below the surface,
## closed in on most sides. Vector3.INF when none is found.
func _find_cave(around: Vector2) -> Vector3:
	var w := world()
	for ring in 16:
		for p in TerrainShape._ring_points(ring):
			var c := around + Vector2(p) * 24.0
			var h := w.shape.height_at(c.x, c.y)
			if h < 10.0:
				continue
			var d := 10.0
			while d < 70.0:
				var at := Vector3(c.x, h - d, c.y)
				if w.terrain_sdf(at) > 1.0 and NestSurvey.enclosure_at(w.terrain_sdf, at) >= 0.85:
					return at
				d += 3.0
	return Vector3.INF


func run() -> void:
	var m := main()
	check(await wait_for_landing(), "The dragon lands")
	check(m.ambience == null, "A run without a screen has no ambience of its own")
	var amb := m.ensure_ambience()
	check(amb != null and amb.get_parent() == m, "The ambience is a child of Main")
	check(m.ensure_ambience() == amb, "Only one")
	var waited := 0
	while not amb.is_ready() and waited < 600:
		await wait_frames(1)
		waited += 1
	note("loop_bake_frames", waited)
	check(amb.is_ready(), "The loops are baked on a worker thread")
	check(not amb.has_node("CaveHum"), "No cave hum loop")
	for id: StringName in [AmbienceRules.WIND, AmbienceRules.WIND_RUSH, AmbienceRules.WIND_HOWL, AmbienceRules.WATER]:
		var p := amb.get_node(String(id).capitalize().replace(" ", "")) as AudioStreamPlayer
		check(p != null and p.stream is AudioStreamWAV and (p.stream as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD,
				"The %s loop plays a looping stream" % id)
		check(p != null and p.bus == &"Effects" and (p.playing or p.stream_paused), "The %s loop plays (or waits, paused while silent) on Effects" % id)
	amb.busy = 10.0  # ten times the calls, so a few seconds hear several
	var w := world()
	var cam := camera()
	DebugConsole.execute("timescale 0")

	# A forest at noon, on the ground.
	var start := Vector2(cam.global_position.x, cam.global_position.z)
	var forest := w.biomes.find(w.shape, &"forest", start)
	var forest_def := w.biomes.get_by_id(&"forest")
	var ground := Vector3(forest.x, w.shape.height_at(forest.x, forest.y) + 2.0, forest.y)
	DebugConsole.execute("time 12")
	await _hold(cam, ground, 4.0)
	note("forest_noon", amb.describe())
	check(amb.biome == &"forest", "It hears the forest (%s)" % amb.biome)
	check(_level(amb, AmbienceRules.WIND) < 0.25 and _level(amb, AmbienceRules.WIND_RUSH) < 0.02, "Standing in the forest: at most a breath of wind (breeze %.2f, rush %.2f)" % [_level(amb, AmbienceRules.WIND), _level(amb, AmbienceRules.WIND_RUSH)])
	check(_level(amb, AmbienceRules.WIND_HOWL) < 0.02, "No howl without a storm (%.2f)" % _level(amb, AmbienceRules.WIND_HOWL))
	check(amb.echo < 0.01 and Ambience.echo_on_bus() < 0.01, "No echo outside")
	check(float(amb.rates["day"]) > 0.0 and float(amb.rates["night"]) == 0.0, "Birds by day, no crickets")
	var birds := _count(amb, forest_def.day_calls)
	note("forest_day_calls_4s", birds)
	check(birds >= 3, "Birds call round the listener (%d in 4 s at x10)" % birds)
	check(_count(amb, forest_def.night_calls) == 0, "No night calls at noon")

	# The same place at midnight.
	DebugConsole.execute("time 0")
	await _hold(cam, ground, 4.0)
	note("forest_night", amb.describe())
	check(float(amb.rates["day"]) == 0.0 and float(amb.rates["night"]) > 0.0, "Crickets and owls at night, no birds")
	var night := _count(amb, forest_def.night_calls)
	note("forest_night_calls_4s", night)
	check(night >= 2, "Night calls round the listener (%d in 4 s at x10)" % night)
	DebugConsole.execute("time 12")

	# On the sea.
	var sea := w.shape.find_water(forest, 5.0)
	check(sea != Vector2.INF, "There is sea or a lake")
	var water_before := _level(amb, AmbienceRules.WATER)
	await _hold(cam, Vector3(sea.x, TerrainShape.SEA_LEVEL + 2.0, sea.y), 3.0)
	note("sea", amb.describe())
	note("water_inland", water_before)
	check(_level(amb, AmbienceRules.WATER) > 0.8, "The sea is loud on it (%.2f)" % _level(amb, AmbienceRules.WATER))
	check(_level(amb, AmbienceRules.WATER) > water_before + 0.3, "Louder than inland in the forest (%.2f)" % water_before)
	await _hold(cam, Vector3(sea.x, TerrainShape.SEA_LEVEL + 250.0, sea.y), 3.0)
	check(_level(amb, AmbienceRules.WATER) < 0.05, "Not heard 250 m above it (%.2f)" % _level(amb, AmbienceRules.WATER))

	# Flying fast and high over the forest.
	var wind_player := amb.get_node("WindRush") as AudioStreamPlayer
	var calm_pitch := wind_player.pitch_scale
	var high := ground + Vector3.UP * 150.0
	cam.global_position = high
	for i in 240:
		await wait_frames(1)
		high += Vector3(40.0 / 60.0, 0.0, 0.0)
		cam.global_position = Vector3(high.x, w.shape.height_at(high.x, high.z) + 150.0, high.z)
	note("flying", amb.describe())
	check(amb.speed > 25.0, "It measures the speed (%.0f m/s)" % amb.speed)
	check(_level(amb, AmbienceRules.WIND_RUSH) > 0.6, "Fast and high: the air rushes (%.2f)" % _level(amb, AmbienceRules.WIND_RUSH))
	check(wind_player.pitch_scale > calm_pitch + 0.2, "and a higher one (%.2f -> %.2f)" % [calm_pitch, wind_player.pitch_scale])
	check(float(amb.rates["day"]) == 0.0, "No birds 150 m up")

	# In a cave.
	var cave := _find_cave(forest)
	check(cave != Vector3.INF, "A cave is found near the forest")
	if cave != Vector3.INF:
		await _hold(cam, cave, 5.0)
		note("cave", amb.describe())
		check(amb.in_cave > 0.8, "It knows it is in a cave (enclosure %.2f)" % amb.enclosure)
		check(amb.echo > AmbienceRules.ECHO_WET * 0.7 and Ambience.echo_on_bus() > AmbienceRules.ECHO_WET * 0.7,
				"Sounds echo in it (wet %.2f on Effects)" % Ambience.echo_on_bus())
		for id: StringName in [AmbienceRules.WIND, AmbienceRules.WIND_RUSH, AmbienceRules.WIND_HOWL]:
			check(_level(amb, id) < 0.03, "No %s in it (%.2f)" % [id, _level(amb, id)])
		check(float(amb.rates["day"]) == 0.0, "No birds in it")
		var cues := main().session.cues
		var above := Vector3(cave.x + 30.0, w.shape.height_at(cave.x + 30.0, cave.z) + 1.0, cave.z)
		var muted := int(cues.muted.get(&"hit", 0))
		check(not cues.play_at(&"hit", above) and int(cues.muted.get(&"hit", 0)) == muted + 1,
				"A sound outside the cave is not heard in it")
		check(cues.play_at(&"hit", cave + Vector3(2.0, 0.0, 0.0)), "A sound beside the listener is")
		await _hold(cam, ground, 3.0)
		check(amb.echo < 0.05, "Out of the cave, the echo fades (%.2f)" % amb.echo)
		check(cues.play_at(&"hit", above), "and the world outside is heard again")

	# The console.
	check(DebugConsole.execute("ambience").contains("wind"), "`ambience` says what is heard")
	var before := int(amb.played.get(&"owl", 0))
	check(DebugConsole.execute("ambience owl").begins_with("Calling") and int(amb.played.get(&"owl", 0)) == before + 1, "`ambience <id>` plays a call")
	check(DebugConsole.execute("ambience busy 2").contains("x2") and amb.busy == 2.0, "`ambience busy` sets the ratio")
	check(DebugConsole.execute("ambience nope").begins_with("No sound"), "An unknown sound is refused")
	note("played", amb.played)

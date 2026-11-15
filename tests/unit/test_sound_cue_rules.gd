extends GutTest
## SoundCueRules: who hears a server cue, at what pitch, and how often.


func _def(max_distance: float, size_pitch: bool = true) -> SoundDef:
	var d := SoundDef.new()
	d.id = &"test"
	d.max_distance = max_distance
	d.size_pitch = size_pitch
	return d


func test_reach_grows_with_size_within_limits() -> void:
	var d := _def(100.0)
	assert_almost_eq(SoundCueRules.reach(d, 1.0), 100.0, 0.001)
	assert_almost_eq(SoundCueRules.reach(d, 4.0), 200.0, 0.001)
	assert_almost_eq(SoundCueRules.reach(d, 100.0), 200.0, 0.001, "at most twice")
	assert_almost_eq(SoundCueRules.reach(d, 0.01), 50.0, 0.001, "at least half")


func test_pitch_lower_for_bigger_unless_fixed() -> void:
	assert_almost_eq(SoundCueRules.pitch(_def(10.0), 4.0), 0.5, 0.001)
	assert_almost_eq(SoundCueRules.pitch(_def(10.0), 0.25), 2.0, 0.001)
	assert_eq(SoundCueRules.pitch(_def(10.0, false), 4.0), 1.0, "a chime keeps its pitch")


func test_hearers_within_reach_except_one() -> void:
	var listeners := {2: Vector3(10, 0, 0), 3: Vector3(500, 0, 0), 4: Vector3(0, 0, -40)}
	var heard := SoundCueRules.hearers(Vector3.ZERO, 50.0, listeners)
	heard.sort()
	assert_eq(heard, [2, 4] as Array[int])
	assert_eq(SoundCueRules.hearers(Vector3.ZERO, 50.0, listeners, 2), [4] as Array[int], "the owner of its own grunt is left out")
	assert_eq(SoundCueRules.hearers(Vector3.ZERO, 50.0, {}), [] as Array[int])


func test_listener_slack() -> void:
	assert_true(SoundCueRules.hears(Vector3.ZERO, Vector3(54, 0, 0), 50.0), "a little past the reach: the camera is behind the dragon")
	assert_false(SoundCueRules.hears(Vector3.ZERO, Vector3(60, 0, 0), 50.0))


func test_allow_gates_per_key() -> void:
	var g := SoundCueRules.new()
	assert_true(g.allow("hit 1", 0.0, 0.5))
	assert_false(g.allow("hit 1", 0.3, 0.5), "too soon")
	assert_true(g.allow("hit 2", 0.3, 0.5), "another target is its own")
	assert_true(g.allow("hit 1", 0.5, 0.5))
	g.prune(100.0)
	assert_true(g.allow("hit 1", 100.1, 0.5), "pruned keys start over")

extends GutTest
## HuntRules: when the hunt sense may start, how long it lasts and rests,
## who it reaches and how brightly it glows. See docs/design/hunting.md.


func test_refused_for_eggs_the_dead_and_while_resting() -> void:
	assert_eq(HuntRules.refusal(false, false, 10.0, -INF), "")
	assert_string_contains(HuntRules.refusal(true, false, 10.0, -INF), "egg")
	assert_string_contains(HuntRules.refusal(false, true, 10.0, -INF), "dead")
	assert_eq(HuntRules.refusal(false, false, 10.0, 21.5), "Your senses need rest (12 s)")
	assert_eq(HuntRules.refusal(false, false, 21.5, 21.5), "")


func test_lasts_its_seconds_then_rests() -> void:
	assert_true(HuntRules.active(10.0, 10.0, 6.0))
	assert_true(HuntRules.active(15.9, 10.0, 6.0))
	assert_false(HuntRules.active(16.0, 10.0, 6.0))
	assert_false(HuntRules.active(9.9, 10.0, 6.0))
	assert_eq(HuntRules.rest_until(10.0, 6.0, 20.0), 36.0)


func test_reach() -> void:
	assert_true(HuntRules.in_range(Vector3.ZERO, Vector3(69.0, 5.0, 0.0), 70.0))
	assert_false(HuntRules.in_range(Vector3.ZERO, Vector3(70.0, 5.0, 0.0), 70.0))


func test_glow_comes_up_pulses_and_fades() -> void:
	assert_eq(HuntRules.glow(9.0, 10.0, 6.0), 0.0, "Not before")
	assert_eq(HuntRules.glow(10.0, 10.0, 6.0), 0.0, "Starts dark")
	assert_almost_eq(HuntRules.glow(10.0 + HuntRules.FADE_IN, 10.0, 6.0), 1.0 - HuntRules.PULSE_DEPTH * 0.5 * (1.0 - cos(HuntRules.FADE_IN * TAU * HuntRules.PULSE_RATE)), 0.001)
	for i in 30:
		var g := HuntRules.glow(10.3 + i * 0.1, 10.0, 6.0)
		assert_between(g, 0.0, 1.0)
	assert_lt(HuntRules.glow(15.9, 10.0, 6.0), 0.11, "Nearly out at the end")
	assert_eq(HuntRules.glow(16.0, 10.0, 6.0), 0.0, "Out after")
	var mid := HuntRules.glow(12.0, 10.0, 6.0)
	assert_gt(mid, 1.0 - HuntRules.PULSE_DEPTH - 0.001, "A pulse dips at most PULSE_DEPTH")


func test_family_is_not_lit() -> void:
	var n := BuiltNest.new()
	n.owner = "Ann"
	n.partner = "Bob"
	assert_true(HuntRules.is_family("Ann's mate", &"fire", "Bob", &"fire", n), "The pair's mate")
	assert_true(HuntRules.is_family("Bob's young", &"fire", "Bob", &"fire", null), "One's own young without a nest record")
	assert_true(HuntRules.is_family("Mother", &"fire", "Bob", &"fire", null), "One's own species' mother")
	assert_false(HuntRules.is_family("Mother", &"ice", "Bob", &"fire", null), "Another species' mother")
	assert_false(HuntRules.is_family("Wild dragon", &"fire", "Bob", &"fire", n), "A wild dragon")
	assert_false(HuntRules.is_family("Cid's young", &"fire", "Bob", &"fire", n), "Another nest's young")


func test_marks_last_a_while_after_the_sense() -> void:
	var until := HuntRules.mark_until(10.0, 6.0)
	assert_eq(until, 16.0 + HuntRules.MARK_KEEP)
	assert_true(HuntRules.marked(16.0 + HuntRules.MARK_KEEP, until))
	assert_false(HuntRules.marked(16.1 + HuntRules.MARK_KEEP, until))
	assert_false(HuntRules.marked(0.0, -INF), "No mark")


func test_a_hunted_kill_pays_more() -> void:
	var lv := LevellingDef.new()
	assert_eq(LevelRules.hunt_kill_xp(40.0, false, lv), LevelRules.kill_xp(40.0, lv))
	assert_eq(LevelRules.hunt_kill_xp(40.0, true, lv), LevelRules.kill_xp(40.0, lv) * lv.hunt_xp_factor)
	assert_eq(LevelRules.hunt_kill_xp(0.5, true, lv), lv.xp_min_kill * lv.hunt_xp_factor, "Small prey too")
	assert_gt(LevelRules.def().hunt_xp_factor, 1.0, "The shipped levelling pays more for a hunt")

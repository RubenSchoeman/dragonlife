extends GutTest


func test_vec_rounds_to_centimetres() -> void:
	assert_eq(StateDump.vec(Vector3(1.234, -0.006, 10.0)), [1.23, -0.01, 10.0])


func test_vitals_lists_each_stat_as_value_and_max() -> void:
	var v := Vitals.new()
	v.health.max_value = 200.0
	v.health.set_value(150.04)
	var d := StateDump.vitals(v)
	assert_eq(d["health"], [150.0, 200.0])
	for key in ["food", "water", "stamina", "energy", "dead", "asleep", "exhausted"]:
		assert_has(d, key)
	assert_false(d.has("respawn_in"))
	assert_eq(StateDump.vitals(null), {})


func test_dead_vitals_say_when_they_respawn() -> void:
	var v := Vitals.new()
	v.dead = true
	v.respawn_in = 4.26
	assert_eq(StateDump.vitals(v)["respawn_in"], 4.3)


func test_cooldowns_only_the_ones_running() -> void:
	var c := ActionCooldowns.new()
	assert_eq(StateDump.cooldowns(c), {})
	c.press(ActionCooldowns.CLAW, 1.5)
	c.step(0.25)
	assert_eq(StateDump.cooldowns(c), {"claw": 1.25})


func test_motion_names_the_mode() -> void:
	var m := DragonMotion.new()
	m.mode = DragonMode.AIR
	m.velocity = Vector3(3, 0, 4)
	var d := StateDump.motion(m)
	assert_eq(d["mode"], "air")
	assert_eq(d["vel"], [3.0, 0.0, 4.0])
	assert_almost_eq(float(d["speed"]), 5.0, 0.01)


func test_clock() -> void:
	var c := WorldClock.new(6.0)
	var d := StateDump.clock(c)
	assert_eq(d["day"], c.day())
	assert_almost_eq(float(d["hour"]), 6.0, 0.01)
	assert_has(d, "night")


func test_nearby_filters_sorts_and_limits() -> void:
	var entries: Array[Dictionary] = [
		{"id": 1, "pos": Vector3(30, 0, 0)},
		{"id": 2, "pos": Vector3(5, 0, 0)},
		{"id": 3, "pos": Vector3(100, 0, 0)},
		{"id": 4, "pos": Vector3(0, 10, 0)},
	]
	var near := StateDump.nearby(Vector3.ZERO, 50.0, entries)
	assert_eq(near.map(func(e: Dictionary) -> int: return e["id"]), [2, 4, 1])
	assert_eq(near[0]["dist"], 5.0)
	assert_eq(near[0]["pos"], [5.0, 0.0, 0.0])
	assert_true(entries[1]["pos"] is Vector3, "the input is not changed")
	assert_eq(StateDump.nearby(Vector3.ZERO, 50.0, entries, 1).size(), 1)


func test_no_session_is_no_game() -> void:
	var d := StateDump.of_session(null, 60.0)
	assert_eq(d["game"], false)
	assert_has(d, "physics_frame")

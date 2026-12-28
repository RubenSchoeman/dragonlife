extends GutTest
## Resting and sleeping while clinging (docs/design/gecko_climb.md, task 5):
## still on a surface for a second it rests (no stamina cost); the tail key
## then sleeps and wakes; asleep, half the food and water drain and twice the
## recovery; a hurt wakes it; time ×8 while every player sleeps.

const DT := 1.0 / 60.0


func _def() -> DragonDef:
	return DragonDef.load_by_id(&"fire")


func test_rests_after_a_second_still_on_a_surface() -> void:
	var m := DragonMotion.new(_def())
	m.surface = {"gap": DragonClimb.HOLD, "normal": Vector3(0, 0, 1), "at_y": 0.0, "top": INF}
	m.start_cling()
	var still := DragonInput.new()
	for i in 30:
		m.step(still, false, -10.0, DT)
	assert_false(m.resting(), "half a second: just hanging")
	for i in 40:
		m.step(still, false, -10.0, DT)
	assert_true(m.resting(), "a second still: resting")
	var go := DragonInput.new()
	go.move = Vector2(0, 1)
	m.step(go, false, -10.0, DT)
	assert_false(m.resting(), "moving ends it at once")


func test_activities_for_resting_and_sleeping() -> void:
	var def := _def()
	assert_eq(VitalsActivity.of(def, DragonMode.CLING, false, 0.0, 0.0), VitalsActivity.HANG)
	assert_eq(VitalsActivity.of(def, DragonMode.CLING, false, 0.0, 0.0, true), VitalsActivity.CLING_REST)
	assert_eq(VitalsActivity.of(def, DragonMode.CLING, false, 0.0, 0.0, true, true), VitalsActivity.SLEEP)
	assert_eq(VitalsActivity.stamina_cost(def, VitalsActivity.CLING_REST), 0.0, "resting costs no stamina")
	assert_eq(VitalsActivity.stamina_cost(def, VitalsActivity.SLEEP), 0.0)
	assert_almost_eq(VitalsActivity.drain(VitalsActivity.SLEEP), 0.5, 0.001, "half the drain asleep")
	assert_eq(VitalsActivity.NAMES.size(), VitalsActivity.DRAIN.size())


func test_sleep_recovers_twice_as_fast_and_drains_half() -> void:
	var ratios := WorldSettings.new()
	var awake := Vitals.new(_def())
	var asleep := Vitals.new(_def())
	for v: Vitals in [awake, asleep]:
		v.stamina.value = 10.0
		v.health.value = v.health.max_value * 0.5
	for i in 600:
		awake.step(VitalsActivity.CLING_REST, ratios, DT)
		asleep.step(VitalsActivity.SLEEP, ratios, DT)
	var awake_gain := awake.stamina.value - 10.0
	assert_gt(awake_gain, 0.0, "resting gets stamina back")
	assert_almost_eq(asleep.stamina.value - 10.0, minf(awake_gain * 2.0, asleep.stamina.max_value - 10.0), 1.0, "twice as fast asleep")
	assert_gt(asleep.health.value, awake.health.value, "heals faster asleep")
	var fresh := Vitals.new(_def())
	var sleeper := Vitals.new(_def())
	for i in 600:
		fresh.step(VitalsActivity.CLING_REST, ratios, DT)
		sleeper.step(VitalsActivity.SLEEP, ratios, DT)
	var used := fresh.food.max_value - fresh.food.value
	assert_almost_eq(sleeper.food.max_value - sleeper.food.value, used * 0.5, used * 0.05, "half the food")


func test_a_hurt_or_death_wakes_it_and_the_flag_reaches_the_owner() -> void:
	var v := Vitals.new(_def())
	v.asleep = true
	var copy := Vitals.new(_def())
	assert_true(copy.apply_packed(v.pack()))
	assert_true(copy.asleep, "the owner's copy knows")
	v.damage(1.0, WorldSettings.new())
	assert_false(v.asleep, "a hurt wakes it")
	v.asleep = true
	v.die()
	assert_false(v.asleep)


func test_the_tail_key_sleeps_and_wakes_only_while_resting() -> void:
	assert_true(DragonSleep.takes_tail_key(true, false), "resting: Z sleeps")
	assert_true(DragonSleep.takes_tail_key(false, true), "asleep: Z wakes")
	assert_false(DragonSleep.takes_tail_key(false, false), "otherwise the tail sweep")
	assert_true(DragonSleep.press(false, true, false, false))
	assert_false(DragonSleep.press(true, true, false, false), "Z again wakes")
	assert_false(DragonSleep.press(false, false, false, false), "not clinging still")
	assert_false(DragonSleep.press(false, true, true, false), "not an egg")
	assert_true(DragonSleep.wakes(DragonMode.AIR, false), "let go: awake")
	assert_false(DragonSleep.wakes(DragonMode.CLING, false))


func test_time_runs_eight_times_while_every_player_sleeps() -> void:
	assert_eq(SleepTime.speed(1, 1, 1.0), 8.0, "singleplayer asleep")
	assert_eq(SleepTime.speed(0, 1, 4.0), 4.0, "awake: the time menu's speed")
	assert_eq(SleepTime.speed(1, 3, 1.0), 1.0, "one of three asleep")
	assert_eq(SleepTime.speed(3, 3, 1.0), 8.0, "everyone")
	assert_eq(SleepTime.speed(0, 0, 1.0), 1.0, "nobody there")


func test_the_state_carries_rest_and_sleep() -> void:
	var a := DragonState.new()
	a.resting = true
	a.asleep = true
	a.first_person = true
	var b := DragonState.unpack(a.pack())
	assert_true(b.resting and b.asleep and b.first_person)
	var c := DragonState.unpack(DragonState.new().pack())
	assert_false(c.resting or c.asleep)

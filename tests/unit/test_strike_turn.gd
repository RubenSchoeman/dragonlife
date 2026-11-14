extends GutTest
## StrikeTurn: claw and teeth in turn, a pause between strikes.


func test_claw_and_bite_in_turn_with_a_pause() -> void:
	var turn := StrikeTurn.new()
	var strikes: Array[String] = []
	var times: Array[float] = []
	var t := 0.0
	while t < StrikeTurn.PAUSE * 3.5:
		turn.tick(0.05)
		turn.pick(true, true)
		assert_false(turn.claw and turn.bite, "never both at once")
		if turn.claw or turn.bite:
			strikes.append("claw" if turn.claw else "bite")
			times.append(t)
		t += 0.05
	assert_eq(strikes, ["claw", "bite", "claw", "bite"] as Array[String])
	assert_gt(times[1] - times[0], StrikeTurn.PAUSE - 0.06)


func test_strikes_with_what_reaches() -> void:
	var turn := StrikeTurn.new()
	turn.tick(0.1)
	turn.pick(false, false)
	assert_false(turn.claw or turn.bite, "nothing in reach")
	turn.pick(false, true)
	assert_true(turn.bite, "only the teeth reach")
	turn.tick(StrikeTurn.PAUSE + 0.1)
	assert_false(turn.bite, "a strike lasts a tick")
	turn.pick(false, true)
	assert_true(turn.bite, "the teeth again when the claw does not reach")

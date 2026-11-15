extends GutTest
## PerfStats: time per part of the game, its load per second and per frame.


func before_each() -> void:
	PerfStats.reset()


func after_all() -> void:
	PerfStats.reset()


func test_calls_average_worst_and_load() -> void:
	PerfStats.add(&"fauna", 100)
	PerfStats.add(&"fauna", 300)
	PerfStats.add(&"wild", 50)
	var r := PerfStats.report(2.0)
	assert_eq(r["fauna"]["calls"], 2)
	assert_almost_eq(float(r["fauna"]["avg_us"]), 200.0, 0.01)
	assert_eq(r["fauna"]["max_us"], 300)
	assert_almost_eq(float(r["fauna"]["ms_per_s"]), 0.2, 0.001, "400 µs over 2 s is 0.2 ms per second")
	assert_almost_eq(PerfStats.load_of(&"wild", 1.0), 0.05, 0.001)
	assert_eq(PerfStats.load_of(&"nothing", 1.0), 0.0, "an unmeasured part costs nothing")


func test_reset_forgets() -> void:
	PerfStats.add(&"fauna", 100)
	PerfStats.reset()
	assert_true(PerfStats.report(1.0).is_empty())


func test_frame_parts_count_since_the_last_frame() -> void:
	PerfStats.add(&"dragon_pose", 40)
	PerfStats.add(&"dragon_pose", 60)
	var frame := PerfStats.frame_parts()
	assert_eq(frame[&"dragon_pose"], 100, "both dragons' poses this frame")
	assert_true(PerfStats.frame_parts().is_empty(), "the next frame starts empty")
	assert_eq(PerfStats.report(1.0)["dragon_pose"]["calls"], 2, "the totals keep counting")


func test_since_measures_up_to_now() -> void:
	var t := Time.get_ticks_usec() - 1000
	PerfStats.since(&"x", t)
	assert_gte(int(PerfStats.report(1.0)["x"]["max_us"]), 1000)


func test_describe_lists_heaviest_first() -> void:
	PerfStats.add(&"light", 10)
	PerfStats.add(&"heavy", 1000)
	var text := PerfStats.describe(1.0)
	assert_lt(text.find("heavy"), text.find("light"))

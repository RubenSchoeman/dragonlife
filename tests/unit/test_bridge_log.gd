extends GutTest


func test_take_returns_lines_since_last_call() -> void:
	var log := BridgeLog.new()
	log._log_message("one\ntwo\n", false)
	log._log_message("bad", true)
	assert_eq(log.take(), PackedStringArray(["one", "two", "ERROR: bad"]))
	assert_eq(log.take().size(), 0)


func test_keeps_only_the_newest() -> void:
	var log := BridgeLog.new()
	log.limit = 3
	for i in 5:
		log.add(str(i))
	assert_eq(log.take(), PackedStringArray(["2", "3", "4"]))
	assert_eq(log.dropped, 2)

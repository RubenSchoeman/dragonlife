extends GutTest


func test_parses_key_value() -> void:
	var out := Cmdline.parse(PackedStringArray(["--scenario=smoke", "--out=/tmp/x"]))
	assert_eq(out["scenario"], "smoke")
	assert_eq(out["out"], "/tmp/x")


func test_bare_flag_is_true() -> void:
	assert_eq(Cmdline.parse(PackedStringArray(["--server"]))["server"], "true")


func test_ignores_non_flags_and_keeps_equals_in_value() -> void:
	var out := Cmdline.parse(PackedStringArray(["positional", "--a=b=c"]))
	assert_eq(out.size(), 1)
	assert_eq(out["a"], "b=c")

extends GutTest

var registry: CommandRegistry


func before_each() -> void:
	registry = CommandRegistry.new()


func test_executes_command_with_args() -> void:
	registry.register("echo", func(a: PackedStringArray) -> String: return " ".join(a), "Echo")
	assert_eq(registry.execute("echo hello  world"), "hello world")


func test_unknown_command() -> void:
	assert_eq(registry.execute("nope"), "Unknown command: nope")


func test_empty_line_and_null_result() -> void:
	registry.register("noop", func(_a: PackedStringArray) -> void: pass)
	assert_eq(registry.execute("   "), "")
	assert_eq(registry.execute("noop"), "")


func test_help_lists_sorted_names() -> void:
	registry.register("b", func(_a: PackedStringArray) -> String: return "", "second")
	registry.register("a", func(_a: PackedStringArray) -> String: return "", "first")
	assert_eq(registry.help_text(), "a - first\nb - second")

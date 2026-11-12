class_name CommandRegistry
extends RefCounted
## Named text commands for the debug console, scenarios and cheats.
## A command is a Callable taking a PackedStringArray of arguments and
## returning a String (the output shown to the user).

var _commands := {}


func register(command_name: String, callable: Callable, help: String = "") -> void:
	_commands[command_name] = {"callable": callable, "help": help}


func has(command_name: String) -> bool:
	return _commands.has(command_name)


func names() -> PackedStringArray:
	var out := PackedStringArray(_commands.keys())
	out.sort()
	return out


func help_text() -> String:
	var lines := PackedStringArray()
	for n in names():
		lines.append("%s - %s" % [n, _commands[n]["help"]])
	return "\n".join(lines)


func execute(line: String) -> String:
	var parts := line.strip_edges().split(" ", false)
	if parts.is_empty():
		return ""
	var command_name := parts[0]
	if not _commands.has(command_name):
		return "Unknown command: %s" % command_name
	var result: Variant = _commands[command_name]["callable"].call(parts.slice(1))
	return "" if result == null else str(result)

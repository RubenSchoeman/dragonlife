extends Node
## Autoload `DebugConsole`. Phase 0 stub: command registry only, no on-screen
## UI yet. Features register their cheat/debug commands here.

var registry := CommandRegistry.new()

## A line for the on-screen console from something that finished later
## (a command that measures over time). ConsoleOverlay shows it.
signal posted(text: String)


func _ready() -> void:
	registry.register("help", func(_a: PackedStringArray) -> String: return registry.help_text(), "List commands")
	registry.register("quit", _cmd_quit, "Quit the game")
	registry.register("content", func(_a: PackedStringArray) -> String: return ContentRegistry.describe(),
			"List the content (biomes, flora, foods, fauna, dragons) and any problems with it")


func register(command_name: String, callable: Callable, help: String = "") -> void:
	registry.register(command_name, callable, help)


func execute(line: String) -> String:
	return registry.execute(line)


## Shows `text` in the console (and the log) later than its command.
func post(text: String) -> void:
	print("[console] " + text)
	posted.emit(text)


func _cmd_quit(_args: PackedStringArray) -> String:
	get_tree().quit()
	return "Quitting"

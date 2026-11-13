class_name ServerConsole
extends Node
## Dedicated server only: reads debug commands typed into the terminal
## (standard input), one per line, and prints the answer. `quit` stops the
## server cleanly, which saves the world; Ctrl+C or a kill stops it without
## saving (Godot gets no chance to run code), losing up to one autosave.

var _thread: Thread


func _ready() -> void:
	_thread = Thread.new()
	_thread.start(_read_lines)


func _read_lines() -> void:
	while true:
		var line := OS.read_string_from_stdin(4096)
		if line.is_empty():
			return  # standard input closed (e.g. started in the background)
		_run.call_deferred(line.strip_edges())


func _run(line: String) -> void:
	if not line.is_empty():
		print(DebugConsole.execute(line))

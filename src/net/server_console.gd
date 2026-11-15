class_name ServerConsole
extends Node
## Dedicated server only: reads debug commands typed into the terminal
## (standard input), one per line, and prints the answer. `quit` stops the
## server cleanly, which saves the world; Ctrl+C or a kill stops it without
## saving (Godot gets no chance to run code), losing up to one autosave.
## The reading thread stops after `quit`, so the process can end (a thread
## still waiting for a line would hold it until standard input closes).

var _thread: Thread


func _ready() -> void:
	_thread = Thread.new()
	_thread.start(_read_lines)


func _read_lines() -> void:
	while true:
		var line := OS.read_string_from_stdin(4096)
		if line.is_empty():
			return  # standard input closed (e.g. started in the background)
		var command := line.strip_edges()
		_run.call_deferred(command)
		if command == "quit":
			return


func _exit_tree() -> void:
	if _thread != null and not _thread.is_alive():
		_thread.wait_to_finish()


func _run(line: String) -> void:
	if not line.is_empty():
		print(DebugConsole.execute(line))

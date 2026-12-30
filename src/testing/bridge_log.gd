class_name BridgeLog
extends Logger
## Keeps the game's printed lines (and errors) for the live-game bridge's
## `log` op: `take()` returns the lines since the last call. Godot may log
## from any thread, so a mutex guards the buffer. Only the newest `limit`
## lines are kept; `dropped` counts the rest.

var limit := 2000
var dropped := 0
var _lines: PackedStringArray = []
var _mutex := Mutex.new()


func _log_message(message: String, error: bool) -> void:
	for line in message.strip_edges(false, true).split("\n"):
		add(("ERROR: " if error else "") + line)


func _log_error(function: String, file: String, line: int, code: String, rationale: String,
		_editor_notify: bool, error_type: int, _script_backtrace: Array[ScriptBacktrace]) -> void:
	var kind := "WARNING" if error_type == ERROR_TYPE_WARNING else "ERROR"
	add("%s: %s (%s:%d %s)" % [kind, rationale if not rationale.is_empty() else code, file, line, function])


func add(line: String) -> void:
	_mutex.lock()
	_lines.append(line)
	if _lines.size() > limit:
		dropped += _lines.size() - limit
		_lines = _lines.slice(_lines.size() - limit)
	_mutex.unlock()


## The lines since the last call, oldest first; the buffer is emptied.
func take() -> PackedStringArray:
	_mutex.lock()
	var out := _lines
	_lines = PackedStringArray()
	_mutex.unlock()
	return out

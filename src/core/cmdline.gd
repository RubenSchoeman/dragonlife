class_name Cmdline
extends RefCounted
## Parses user command-line arguments (everything after `--`).
## `--key=value` becomes {"key": "value"}; a bare `--flag` becomes {"flag": "true"}.


static func parse(args: PackedStringArray) -> Dictionary:
	var out := {}
	for arg in args:
		if not arg.begins_with("--"):
			continue
		var body := arg.substr(2)
		var eq := body.find("=")
		if eq == -1:
			out[body] = "true"
		else:
			out[body.substr(0, eq)] = body.substr(eq + 1)
	return out


static func user_args() -> Dictionary:
	return parse(OS.get_cmdline_user_args())

class_name EditCommands
extends RefCounted
## Debug console commands for terrain edits (digging).


static func register(session: Session) -> void:
	DebugConsole.register("dig", func(a: PackedStringArray) -> String:
		if not session.is_server():
			return "Only the server can dig by command"
		if a.size() < 3 or not (a[0].is_valid_float() and a[1].is_valid_float() and a[2].is_valid_float()):
			return "usage: dig <x> <y> <z> [radius]"
		var r := a[3].to_float() if a.size() >= 4 and a[3].is_valid_float() else 2.0
		var op := DigOp.remove_sphere(Vector3(a[0].to_float(), a[1].to_float(), a[2].to_float()), r)
		session.dig_at(op)
		return "Dug %.1f m sphere at %.1f %.1f %.1f" % [op.radius, op.center.x, op.center.y, op.center.z],
		"dig <x> <y> <z> [radius]: remove a sphere of terrain (server)")

	DebugConsole.register("level", func(a: PackedStringArray) -> String:
		if not session.is_server():
			return "Only the server can level by command"
		var d := session.local_dragon
		if d == null:
			return "No dragon"
		var r := a[0].to_float() if a.size() >= 1 and a[0].is_valid_float() else TailRules.level_radius(d.def)
		var op := DigOp.level(d.global_position, r)
		session.dig_at(op)
		return "Levelled a %.1f m disc at %.1f %.1f %.1f" % [op.radius, op.center.x, op.center.y, op.center.z],
		"level [radius]: level the ground round the dragon to a flat floor at its feet (cut and fill; server; default as a tail sweep)")

	DebugConsole.register("edits", func(_a: PackedStringArray) -> String:
		return "no world yet" if session.world == null else session.world.edits.describe(),
		"Show the terrain edit log: size, applied here, waiting")

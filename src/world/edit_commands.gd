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

	DebugConsole.register("edits", func(_a: PackedStringArray) -> String:
		return "no world yet" if session.world == null else session.world.edits.describe(),
		"Show the terrain edit log: size, applied here, waiting")

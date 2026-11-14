class_name NetCommands
extends RefCounted
## Debug console commands for the network session.


static func register(session: Session) -> void:
	DebugConsole.register("net", func(_a: PackedStringArray) -> String:
		return session.describe(),
		"Show the network mode, players, reports and rejected moves")

	DebugConsole.register("players", func(_a: PackedStringArray) -> String:
		var lines := PackedStringArray()
		for id: int in session.dragons:
			var d: Dragon = session.dragons[id]
			var p := d.global_position
			lines.append("%d %s (peer %d)%s at %.0f %.0f %.0f, %s" % [id, d.player_name, d.owner_peer,
					" you" if d == session.local_dragon else "", p.x, p.y, p.z, DragonMode.NAMES[d.motion.mode]])
		return "\n".join(lines),
		"List the dragons this machine knows about")

	DebugConsole.register("speed", func(a: PackedStringArray) -> String:
		if a.size() >= 1 and not session.time_control.apply_word(a[0]):
			return "usage: speed [pause|play|faster|slower|1|2|4|8]"
		return session.apply_time_control(),
		"speed [pause|play|faster|slower|1|2|4|8]: the time menu (singleplayer): pause, or run in-game time faster")

	DebugConsole.register("save", func(_a: PackedStringArray) -> String:
		return session.save_world() if session.is_server() else "Only the server saves",
		"Save the world now (server)")

	DebugConsole.register("saveinfo", func(_a: PackedStringArray) -> String:
		if session.world_save == null:
			return "Not saving (started with --nosave, in a scenario, or not the server)"
		return session.world_save.describe(),
		"Show the save folder and what is in it")

class_name ScentCommands
extends RefCounted
## Debug console command for the scent compass.


static func register(session: Session) -> void:
	DebugConsole.register("scent", func(a: PackedStringArray) -> String:
		if a.size() == 2 and a[1].is_valid_float():
			match a[0]:
				"range":
					if not session.is_server():
						return "Only the server sets how far a dragon is smelled"
					session.scents.reach = clampf(a[1].to_float(), 10.0, 1500.0)
					return "Dragons are smelled within %d m" % roundi(session.scents.reach)
				"arch":
					ScentCompass.sag = clampf(a[1].to_float(), 0.0, 200.0)
					return "The compass line's ends hang %d px under its middle" % roundi(ScentCompass.sag)
		if not a.is_empty():
			return "usage: scent [range <metres> | arch <pixels>]"
		var lines := PackedStringArray(["You smell dragons within %d m" % roundi(session.scents.reach)])
		for id: int in session.scents.smelled:
			var b: PlayerBody = session.bodies.get(id)
			if is_instance_valid(b) and session.local_body != null:
				lines.append("  %d %s: %s, %d m" % [id, b.player_name, ScentRules.MOOD_NAMES[session.scents.smelled[id]],
						roundi(b.global_position.distance_to(session.local_body.global_position))])
		for l in session.scents.lairs:
			if session.local_body != null:
				var to := Vector2(l.x - session.local_body.global_position.x, l.y - session.local_body.global_position.z)
				lines.append("  a lair at (%d, %d): %s, %d m" % [l.x, l.y, ScentRules.MOOD_NAMES[l.z], roundi(to.length())])
		return "\n".join(lines),
		"scent [range <metres> | arch <pixels>]: the dragons you smell (the compass); set how far they are smelled (server), or how much the compass line is arched (0 = straight)")

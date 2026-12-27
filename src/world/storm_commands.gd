class_name StormCommands
extends RefCounted
## Debug console commands for storms (docs/design/storms.md, "Console").


static func register(session: Session) -> void:
	DebugConsole.register("storm", func(a: PackedStringArray) -> String:
		var storms := session.storms
		if session.world == null or session.local_body == null:
			return "No world yet"
		var here := session.local_body.global_position
		var flat := Vector2(here.x, here.z)
		var now := session.world.clock.seconds
		var s := session.world.storm
		var kind := StringName(a[1]) if a.size() >= 2 else &""
		match a[0] if a.size() >= 1 else "":
			"":
				return "%s; strikes %d (killed %d, fires %d), drawn here %d" % [s.describe(flat, now), storms.stats["strikes"],
						storms.stats["kills"], storms.stats["fires"], storms.stats["drawn"]]
			"start":
				return storms.start_storm(here, kind)
			"here":
				return storms.start_storm(here, kind, true)
			"stop":
				return storms.stop_storm()
			"strike":
				if not session.is_server():
					return "Only the server strikes"
				var at := Vector3(here.x, storms.ground_y(flat), here.z)
				if a.size() < 2 or a[1] != "here":
					at = storms.pick_point()
					if at == Vector3.INF:
						return "No storm to strike from (storm here, or storm strike here)"
				elif session.local_body.global_position.y > at.y:
					# On you: at your feet when you stand on something high.
					at.y = here.y if session.local_dragon == null or session.local_dragon.motion.mode != DragonMode.AIR else at.y
				var hit := storms.strike(at)
				return "Lightning at %.0f %.0f %.0f, %.0f m from you: killed %d dragons, %d humans, %d animals%s" % [
						at.x, at.y, at.z, at.distance_to(here), hit["dragons"], hit["humans"], hit["creatures"], ", a fire" if hit["fire"] else ""]
			"wind":
				var w := s.wind_at(here, now)
				return "Storm wind here %.1f m/s (%.1f along, %.1f up), strength %.2f, ratio %.2f, at most %.1f m/s" % [
						w.length(), Vector2(w.x, w.z).dot(s.direction()) if s.active() else 0.0, w.y,
						s.strength_at(flat, now), s.wind_ratio, StormWind.max_speed(s.def, s.wind_ratio)]
			"list":
				var names := PackedStringArray()
				for d: StormDef in storms.defs():
					names.append(String(d.id))
				return "Storm kinds: " + ", ".join(names)
		return "usage: storm [start [kind] | here [kind] | stop | strike [here] | wind | list]",
		"storm [start [kind] | here [kind] | stop | strike [here] | wind | list]: show the storm, start one round you (here: on top of you), let it die away, strike lightning (here: on you), the wind where you are")

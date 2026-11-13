class_name SettingsCommands
extends RefCounted
## Debug console commands for the world settings: difficulty ratios and
## creative mode. Anyone can list them; only the server can change them.
## See docs/design/vitals.md ("World settings").


static func register(session: Session) -> void:
	DebugConsole.register("settings", func(_a: PackedStringArray) -> String:
		return session.settings.describe(),
		"Show the world's difficulty ratios and creative mode")

	DebugConsole.register("setting", func(a: PackedStringArray) -> String:
		if not session.is_server():
			return "Only the server can change world settings"
		if a.size() < 2:
			return "usage: setting <%s|creative> <value>" % "|".join(WorldSettings.RATIOS)
		var s := session.settings.copy()
		var error := s.set_text(a[0], a[1])
		if not error.is_empty():
			return error
		session.apply_settings(s)
		return session.settings.describe(),
		"setting <name> <value>: change one world setting (ratio, 1 = normal; creative on/off) (server)")

	DebugConsole.register("difficulty", func(a: PackedStringArray) -> String:
		if a.is_empty():
			return "Difficulty %s (difficulty <%s> to change)" % [session.settings.preset_name(), "|".join(WorldSettings.PRESETS.keys())]
		if not session.is_server():
			return "Only the server can change the difficulty"
		var s := session.settings.copy()
		if not s.apply_preset(a[0]):
			return "usage: difficulty <%s>" % "|".join(WorldSettings.PRESETS.keys())
		session.apply_settings(s)
		return session.settings.describe(),
		"difficulty [easy|normal|hard]: show or set the difficulty preset (server)")

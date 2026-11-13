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

	DebugConsole.register("creative", func(a: PackedStringArray) -> String:
		if a.is_empty():
			return "Creative mode is %s" % ("on" if session.settings.creative else "off")
		if not session.is_server():
			return "Only the server can turn creative mode on or off"
		var s := session.settings.copy()
		var error := s.set_text("creative", a[0])
		if not error.is_empty():
			return "usage: creative [on|off]"
		session.apply_settings(s)
		if s.creative:
			return "Creative mode on: no hunger, thirst, stamina cost or damage; vitals filled"
		return "Creative mode off",
		"creative [on|off]: show or switch creative mode (no drain, no death) (server)")

class_name TargetCommands
extends RefCounted
## Debug console commands `target` and `emote`: what the local dragon targets (R), clear
## it, or target the nearest living thing. This machine only.
## See docs/design/kin.md, "Part c — plan".


static func register(session: Session) -> void:
	DebugConsole.register("target", func(a: PackedStringArray) -> String:
		var t := session.targeting
		var d := session.local_dragon
		if d == null or t == null:
			return "target needs a local dragon"
		if not a.is_empty():
			match a[0]:
				"clear":
					t.clear("console")
				"nearest":
					if not t.pick_nearest(d):
						return "Nothing living within %.0f m" % TargetRules.PICK_RANGE
				_:
					return "usage: target [clear | nearest]"
		return describe(session),
		"target [clear | nearest]: what your dragon targets (R); clear it; target the nearest living thing")
	_register_emote(session)


static func describe(session: Session) -> String:
	var line := Hud.target_line(session)
	return "Target: " + (line if not line.is_empty() else "none")


## Debug console command `emote` (the radial menu's emotes).
static func _register_emote(session: Session) -> void:
	DebugConsole.register("emote", func(a: PackedStringArray) -> String:
		var t := session.targeting
		var d := session.local_dragon
		if d == null or t == null:
			return "emote needs a local dragon"
		var rel := session.emotes.relation_to(t.target_body())
		if a.is_empty() or a[0] == "menu":
			var names := PackedStringArray()
			for e in EmoteRules.menu(rel):
				names.append(String(e))
			return "%s (%s): %s" % [describe(session), rel if rel != &"" else "no emotes", ", ".join(names) if not names.is_empty() else "-"]
		if a[0] == "family":
			return "Family dragons: %s" % [Array(session.emotes.family)]
		if not EmoteRules.exists(StringName(a[0])):
			return "usage: emote [menu | family | <emote>]; emotes: %s" % ", ".join(PackedStringArray(EmoteRules.LABELS.keys()))
		if not t.emote(StringName(a[0])):
			return "Target a dragon first (target nearest)"
		return "You send %s to %s" % [EmoteRules.label(StringName(a[0])).to_lower(), t.target_name()],
		"emote [menu | family | <emote>]: the emotes for your target (hold R); your family; send one (mating_call, follow, all_stay, ...)")

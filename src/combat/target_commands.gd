class_name TargetCommands
extends RefCounted
## Debug console command `target`: what the local dragon targets (R), clear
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


static func describe(session: Session) -> String:
	var line := Hud.target_line(session)
	return "Target: " + (line if not line.is_empty() else "none")

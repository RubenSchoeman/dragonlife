class_name RaidCommands
extends RefCounted
## Debug console commands for raids on nests (server only). See
## docs/design/raids.md.


## The `raids` ratio `raid on` brings back (the last one `raid off` saw).
static var _ratio_before := 1.0


static func register(session: Session) -> void:
	DebugConsole.register("raid", func(a: PackedStringArray) -> String:
		if not session.is_server() or session.world == null:
			return "Only the server knows the raids"
		if not a.is_empty() and (a[0] == "off" or a[0] == "on"):
			return _switch(session, a)
		var d := session.local_dragon
		var n := session.nesting.nest_of(d.player_name) if d != null else null
		if n == null:
			return "You have no built nest"
		var raids := session.raids
		raids.update()
		var sub := a[0] if not a.is_empty() else "info"
		var now := session.world.clock.seconds
		match sub:
			"info":
				return raids.describe(n)
			"warn", "now":
				var t := raids.timer_of(n.id)
				if t.is_empty():
					return raids.describe(n)
				var site := session.fauna.garrisons.find(t["castle"])
				# warn: the horn now, the raid an hour (raid_warning) later; now: both now.
				var at := now + (RaidRules.warning_seconds(site.def, session.world.clock.day_length) if sub == "warn" else 0.0)
				raids.set_next(n.id, at)
				raids.update()
				return raids.describe(n)
		return "usage: raid [info|warn|now|off|on [ratio]]",
		"raid [info|warn|now|off|on [ratio]]: your nest's raider and next raid; warn: the horn now; now: the raid now; off/on: the world's raids ratio (setting raids) (server)")


## `raid off`: the world's `raids` ratio to 0 (parties out turn for home);
## `raid on [ratio]`: back to `ratio`, else the value before `raid off` (1).
static func _switch(session: Session, a: PackedStringArray) -> String:
	var value := "0"
	if a[0] == "on":
		value = a[1] if a.size() > 1 else str(_ratio_before)
	elif session.settings.raids > 0.0:
		_ratio_before = session.settings.raids
	var s := session.settings.copy()
	var error := s.set_text("raids", value)
	if not error.is_empty():
		return error
	if s.raids <= 0.0 and a[0] == "on":
		return "usage: raid on [ratio over 0]"
	session.apply_settings(s)
	session.raids.update()
	return "Raids are %s (raids ratio %s)" % ["on" if s.raids > 0.0 else "off", str(s.raids)]

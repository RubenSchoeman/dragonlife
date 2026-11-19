class_name RaidCommands
extends RefCounted
## Debug console commands for raids on nests (server only). See
## docs/design/raids.md.


static func register(session: Session) -> void:
	DebugConsole.register("raid", func(a: PackedStringArray) -> String:
		if not session.is_server() or session.world == null:
			return "Only the server knows the raids"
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
		return "usage: raid [info|warn|now]",
		"raid [info|warn|now]: your nest's raider and next raid; warn: the horn now; now: the raid now (server)")

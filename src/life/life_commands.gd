class_name LifeCommands
extends RefCounted
## Debug console commands for growing up: `age`, `grow`, `egg`. They act on the
## local player's dragon; changing age is server only.
## See docs/design/life_cycle.md.


static func register(session: Session) -> void:
	DebugConsole.register("age", func(_a: PackedStringArray) -> String:
		var d := session.local_dragon
		if d == null:
			return "no local dragon"
		return describe(d, session),
		"Show the player's age, stage and when it grows next")

	DebugConsole.register("egg", func(_a: PackedStringArray) -> String:
		if session.local_dragon == null or not session.is_server():
			return "Only the server can make an egg (and it needs a local dragon)"
		if not session.make_egg(session.multiplayer.get_unique_id()):
			return "No egg stage in content"
		return describe(session.local_dragon, session),
		"Turn the player into a fresh egg where it stands (server)")

	DebugConsole.register("grow", func(a: PackedStringArray) -> String:
		var d := session.local_dragon
		if d == null or not session.is_server():
			return "Only the server can change age (and it needs a local dragon)"
		if a.size() < 1:
			return "usage: grow <%s|days>" % "|".join(stage_ids())
		var days := 0.0
		if a[0].is_valid_float():
			days = a[0].to_float()
		else:
			var stage := GrowthRules.by_id(StringName(a[0]))
			if stage == null:
				return "Unknown stage %s (%s)" % [a[0], ", ".join(stage_ids())]
			days = stage.from_day
		session.set_player_age(session.multiplayer.get_unique_id(), days)
		return describe(d, session),
		"grow <stage|days>: set the player's age (server)")


static func stage_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for s in GrowthRules.stages():
		out.append(String(s.id))
	return out


## "fire hatchling, day 1.2 (size 0.30); juvenile on day 2.0 (in 16 min)".
static func describe(d: Dragon, session: Session) -> String:
	var text := "%s %s, day %.2f (size %.2f, health %.0f, speed %.1f m/s run, flies: %s)" % [d.species.id, d.stage.id,
			d.age_days, d.size(), d.def.max_health, d.def.run_speed, "yes" if d.stage.can_fly else "no"]
	var next := GrowthRules.next_stage(d.stage)
	if next == null:
		return text + "; fully grown"
	var clock := session.world.clock
	var left := GrowthRules.seconds_until(d.age_days, next.from_day, clock.time_scale, session.settings.growth_speed, clock.day_length)
	var verb := "hatches" if d.is_egg() else "%s" % next.id
	return text + "; %s on day %.1f (in %s)" % [verb, next.from_day, "never (growth stopped)" if is_inf(left) else "%d min %02d s" % [int(left) / 60, int(left) % 60]]

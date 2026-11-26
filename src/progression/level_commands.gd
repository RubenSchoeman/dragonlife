class_name LevelCommands
extends RefCounted
## Debug console commands for levelling: `xp`, `upgrade`. Changing XP and
## resetting upgrades are server only; buying works from a client too.
## See docs/design/levelling.md.


static func register(session: Session) -> void:
	DebugConsole.register("xp", func(a: PackedStringArray) -> String:
		var d := session.local_body
		if d == null:
			return "no local body"
		if a.is_empty():
			return describe(d.experience.xp, d.experience.upgrades)
		if not session.is_server():
			return "Only the server can change XP"
		if a.size() < 2 or not a[1].is_valid_float() or a[0] not in ["add", "set"]:
			return "usage: xp [add|set <amount>]"
		var peer := session.multiplayer.get_unique_id()
		if a[0] == "set":
			session.set_player_xp(peer, a[1].to_float())
		else:
			var player: NetPlayer = session.players.get(peer)
			if player == null:
				return "no player"
			session.give_xp(player, a[1].to_float(), "console")
		return describe(d.experience.xp, d.experience.upgrades),
		"xp [add|set <amount>]: show the player's level and XP, or change it (server; add goes through xp_gain)")
	DebugConsole.register("hunt", func(a: PackedStringArray) -> String:
		var h := session.hunting
		var d := session.local_dragon
		if d == null:
			return "hunt needs a local dragon"
		if a.is_empty() or a[0] != "status":
			var why := h.start_local(true)
			if why != "":
				return why
		var left: Array = h.local_left()
		return "Hunt sense: %.0f s, %.0f m, full again in %.0f s; %s; lit %d animals, %d dragons" % [d.def.hunt_seconds, d.def.hunt_range, d.def.hunt_cooldown,
				"on, %.1f s left (H stops it)" % left[0] if left[0] > 0.0 else ("resting, %.0f s" % left[1] if left[1] > 0.0 else "ready (H), %d %% charged" % roundi(h.local_charge() * 100.0)),
				h.lit_animals.size(), h.lit_dragons.size()],
		"hunt [status]: start the hunt sense now (no rest needed), or say how it stands")
	DebugConsole.register("upgrade", func(a: PackedStringArray) -> String:
		var d := session.local_dragon
		if d == null:
			return "no local dragon"
		if a.is_empty():
			return describe_upgrades(d.experience.xp, d.experience.upgrades)
		var peer := session.multiplayer.get_unique_id()
		if a[0] == "reset":
			if not session.is_server():
				return "Only the server can reset upgrades"
			session.reset_upgrades(peer)
			return describe_upgrades(d.experience.xp, d.experience.upgrades)
		if UpgradeRules.by_id(StringName(a[0])) == null:
			return "unknown upgrade '%s' (%s)" % [a[0], ", ".join(ContentRegistry.ids("upgrades"))]
		var said := session.ask_upgrade(StringName(a[0]))
		return said if said != "" else "asked the server",
		"upgrade [<id>|reset]: list upgrades and points, buy the next rank of one, or take all back (reset: server)")


## "Level 3: 190 XP, 122 to level 4; 2 upgrade points earned, 1 left".
static func describe(xp: float, ranks: Dictionary = {}) -> String:
	var level := LevelRules.level_for(xp)
	var points := LevelRules.points(xp)
	var text := "Level %d: %.0f XP" % [level, xp]
	if level >= LevelRules.def().max_level:
		text += " (max level)"
	else:
		text += ", %.0f to level %d" % [LevelRules.xp_for_level(level + 1) - xp, level + 1]
	return text + "; %d upgrade point%s earned, %d left" % [points, "" if points == 1 else "s", UpgradeRules.points_left(xp, ranks)]


## One line per upgrade with its rank, then the points left.
static func describe_upgrades(xp: float, ranks: Dictionary) -> String:
	var lines := PackedStringArray()
	for u in UpgradeRules.all():
		lines.append("%s (%s): rank %d/%d, cost %d%s" % [u.id, u.display_name, int(ranks.get(String(u.id), 0)), UpgradeRules.rank_cap(u),
				u.cost, ", from level %d" % u.min_level if u.min_level > 1 else ""])
	var left := UpgradeRules.points_left(xp, ranks)
	lines.append("%d upgrade point%s to spend (level %d)" % [left, "" if left == 1 else "s", LevelRules.level_for(xp)])
	return "\n".join(lines)

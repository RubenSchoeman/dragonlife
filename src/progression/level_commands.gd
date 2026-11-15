class_name LevelCommands
extends RefCounted
## Debug console commands for levelling: `xp`. Changing XP is server only.
## See docs/design/levelling.md.


static func register(session: Session) -> void:
	DebugConsole.register("xp", func(a: PackedStringArray) -> String:
		var d := session.local_dragon
		if d == null:
			return "no local dragon"
		if a.is_empty():
			return describe(d.experience.xp)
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
		return describe(d.experience.xp),
		"xp [add|set <amount>]: show the player's level and XP, or change it (server; add goes through xp_gain)")


## "Level 3: 190 XP, 122 to level 4; 2 upgrade points".
static func describe(xp: float) -> String:
	var level := LevelRules.level_for(xp)
	var points := LevelRules.points(xp)
	var text := "Level %d: %.0f XP" % [level, xp]
	if level >= LevelRules.def().max_level:
		text += " (max level)"
	else:
		text += ", %.0f to level %d" % [LevelRules.xp_for_level(level + 1) - xp, level + 1]
	return text + "; %d upgrade point%s earned" % [points, "" if points == 1 else "s"]

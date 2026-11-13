class_name AbilityCommands
extends RefCounted
## Debug console commands for dragon abilities.


static func register(session: Session) -> void:
	DebugConsole.register("ability", func(a: PackedStringArray) -> String:
		var d := session.local_dragon
		if d == null:
			return "no local dragon"
		if a.size() >= 1:
			if not session.is_server():
				return "Only the server can change abilities"
			var ab := AbilityDef.load_by_id(StringName(a[0]))
			if ab == null:
				return "Unknown ability %s (known: %s)" % [a[0], ", ".join(ContentRegistry.ids("abilities"))]
			d.ability = ab
		return AbilityCommands.describe_local(session),
		"ability [id]: show the dragon's ability and bar; with an id, use that ability instead (server, for testing)")

	DebugConsole.register("abilities", func(_a: PackedStringArray) -> String:
		return AbilityCommands.describe_all(),
		"List every ability with its cost and reach")


static func describe_local(session: Session) -> String:
	var d := session.local_dragon
	var ab := d.ability
	var text := "%s: %s; bar %.1f/%.0f" % [d.def.id, "no ability" if ab == null else String(ab.id), d.vitals.energy.value, d.vitals.energy.max_value]
	var player: NetPlayer = session.players.get(session.multiplayer.get_unique_id())
	if player != null:
		text += "; breathed %.1f s, shots %d (last: %s); hits %d (last: %s); boosted digs %d" % [player.breath_seconds, player.shots,
				player.last_shot if player.last_shot != "" else "-", player.ability_hits,
				player.last_ability_hit if player.last_ability_hit != "" else "-", player.boosted_digs]
		var fx := player.effects.describe()
		if not fx.is_empty():
			text += "; " + fx
	var own := d.effects.describe()
	if not own.is_empty():
		text += "; " + own
	if session.is_server() and not session.abilities.stats.is_empty():
		text += "\nworld: %s" % [session.abilities.stats]
	return text


static func describe(ab: AbilityDef) -> String:
	if ab.is_breath():
		return "%s (%s): breath %.0f m ±%.0f°, %.0f/s from the bar, %.0f damage/s, %s" % [
				ab.id, ab.display_name, ab.reach, rad_to_deg(ab.cone_angle), ab.energy_per_second, ab.damage_per_second, ab.effect]
	return "%s (%s): shot at %.0f m/s, %.0f from the bar, every %.1f s, %.0f damage, crater %.1f m, dig boost x%.1f" % [
			ab.id, ab.display_name, ab.speed, ab.energy_per_use, ab.cooldown, ab.damage, ab.crater_radius, ab.dig_boost]


static func describe_all() -> String:
	var lines := PackedStringArray()
	for ab: AbilityDef in ContentRegistry.all("abilities"):
		lines.append(describe(ab))
	return "\n".join(lines)

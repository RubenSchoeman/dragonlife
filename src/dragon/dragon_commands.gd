class_name DragonCommands
extends RefCounted
## Debug console commands for the player's dragon and cameras.


static func register(main: Main) -> void:
	DebugConsole.register("freecam", func(a: PackedStringArray) -> String:
		if a.size() >= 1:
			main.set_freecam(a[0] == "on")
		else:
			main.set_freecam(not main.is_freecam())
		return "Free camera %s" % ("on" if main.is_freecam() else "off"),
		"freecam [on|off]: switch between the dragon and the free-flying camera")

	DebugConsole.register("dragon", func(_a: PackedStringArray) -> String:
		var d := main.dragon
		var p := d.global_position
		return "%s  mode %s  speed %.1f  climb %.1f  height above ground %.1f" % [
				d.def.id, DragonMode.NAMES[d.motion.mode], d.motion.horizontal_speed(), d.motion.velocity.y,
				p.y - main.world.shape.height_at(p.x, p.z)],
		"Show the dragon's type, movement mode and speed")

	DebugConsole.register("drift", func(a: PackedStringArray) -> String:
		if a.size() >= 1 and a[0].is_valid_float():
			DragonMotion.drift_scale = maxf(a[0].to_float(), 0.0)
		var d := main.dragon.def
		return "Drift ×%.2f: the path takes %.2f s to swing round in a turn (air_drift %.2f s; 0 = none)" % [
				DragonMotion.drift_scale, d.air_drift * DragonMotion.drift_scale, d.air_drift],
		"drift [ratio]: how much a flying dragon slides wide in turns (1 = normal, 0 = none; this machine only, until restart)")

	DebugConsole.register("streaks", func(a: PackedStringArray) -> String:
		return DragonCommands.tune_streaks(a),
		"streaks [ratio] | streaks speed <from> <full> | streaks turn <from> <full> | streaks length <s>: wing-tip streaks (until restart)")

	DebugConsole.register("dragontypes", func(_a: PackedStringArray) -> String:
		return DragonCommands.describe_types(),
		"List every dragon species with its main numbers (play one: tools/run.sh -- --dragon=<id>)")


## The `streaks` command: changes a StreakRules knob, then shows them all.
static func tune_streaks(a: PackedStringArray) -> String:
	var num := func(k: int) -> float: return a[k].to_float() if a.size() > k and a[k].is_valid_float() else NAN
	if a.size() >= 1 and a[0].is_valid_float():
		StreakRules.strength = maxf(a[0].to_float(), 0.0)
	elif a.size() >= 3 and a[0] == "speed" and not is_nan(num.call(1)) and not is_nan(num.call(2)):
		StreakRules.speed_from = num.call(1)
		StreakRules.speed_full = num.call(2)
	elif a.size() >= 3 and a[0] == "turn" and not is_nan(num.call(1)) and not is_nan(num.call(2)):
		StreakRules.turn_from = num.call(1)
		StreakRules.turn_full = num.call(2)
	elif a.size() >= 2 and a[0] == "length" and not is_nan(num.call(1)):
		StreakRules.length = maxf(num.call(1), 0.05)
	elif a.size() >= 1:
		return "Usage: streaks [ratio] | speed <from> <full> | turn <from> <full> | length <s>"
	return "Streaks ×%.2f; speed %.2f–%.2f × glide speed; turn %.2f–%.2f g; length %.2f s" % [
			StreakRules.strength, StreakRules.speed_from, StreakRules.speed_full,
			StreakRules.turn_from, StreakRules.turn_full, StreakRules.length]


## One line per species: home biomes, health, flight, swim, bite, dig.
static func describe_types() -> String:
	var lines := PackedStringArray()
	for def: DragonDef in ContentRegistry.all("dragons"):
		lines.append("%s (%s): home %s; health %.0f, stamina %.0f; fly %.0f/%.0f, glide sink %.1f; swim %.1f/%.1f; bite %.0f, claw %.0f; dig %.1f/s r %.1f" % [
				def.id, def.display_name, ", ".join(PackedStringArray(def.home_biomes)), def.max_health, def.max_stamina,
				def.flap_speed, def.flap_sprint_speed, def.glide_sink, def.swim_speed, def.swim_sprint_speed,
				def.bite_damage, def.claw_damage, def.dig_rate, def.dig_radius])
	return "\n".join(lines)

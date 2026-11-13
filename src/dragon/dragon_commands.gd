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

	DebugConsole.register("dragontypes", func(_a: PackedStringArray) -> String:
		return DragonCommands.describe_types(),
		"List every dragon species with its main numbers (play one: tools/run.sh -- --dragon=<id>)")


## One line per species: home biomes, health, flight, swim, bite, dig.
static func describe_types() -> String:
	var lines := PackedStringArray()
	for def: DragonDef in ContentRegistry.all("dragons"):
		lines.append("%s (%s): home %s; health %.0f, stamina %.0f; fly %.0f/%.0f, glide sink %.1f; swim %.1f/%.1f; bite %.0f, claw %.0f; dig %.1f/s r %.1f" % [
				def.id, def.display_name, ", ".join(PackedStringArray(def.home_biomes)), def.max_health, def.max_stamina,
				def.flap_speed, def.flap_sprint_speed, def.glide_sink, def.swim_speed, def.swim_sprint_speed,
				def.bite_damage, def.claw_damage, def.dig_rate, def.dig_radius])
	return "\n".join(lines)

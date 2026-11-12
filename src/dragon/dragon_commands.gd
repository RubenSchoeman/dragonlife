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

	DebugConsole.register("flapallowed", func(a: PackedStringArray) -> String:
		if a.size() >= 1:
			main.dragon.motion.flap_allowed = a[0] == "on"
		return "Flapping %s" % ("allowed" if main.dragon.motion.flap_allowed else "not allowed"),
		"flapallowed [on|off]: allow or forbid flapping (stand-in for stamina)")

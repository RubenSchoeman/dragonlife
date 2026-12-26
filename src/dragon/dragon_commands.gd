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
		if d == null:
			var h := main.body as HumanBody
			if h == null:
				return "No body"
			var hp := h.global_position
			return "human  mode %s  speed %.1f  climb %.1f  height above ground %.1f" % [
					DragonMode.NAMES[h.motion.mode], h.motion.horizontal_speed(), h.motion.velocity.y,
					hp.y - main.world.shape.height_at(hp.x, hp.z)]
		var p := d.global_position
		return "%s  mode %s  speed %.1f  climb %.1f  height above ground %.1f" % [
				d.def.id, DragonMode.NAMES[d.motion.mode], d.motion.horizontal_speed(), d.motion.velocity.y,
				p.y - main.world.shape.height_at(p.x, p.z)],
		"Show the dragon's type, movement mode and speed")

	DebugConsole.register("circle", func(a: PackedStringArray) -> String:
		return DragonCommands.circle(main, a),
		"circle [speed] [radius] [height] | circle off: fly round the nearest castle by itself (default 12 m/s, 110 m, 25 m up; a test autopilot)")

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

	DebugConsole.register("scales", func(a: PackedStringArray) -> String:
		return DragonCommands.scales(main, a),
		"scales [on|off]: the dragons' scales (rebuilds every dragon on this machine; until restart)")

	DebugConsole.register("dragontypes", func(_a: PackedStringArray) -> String:
		return DragonCommands.describe_types(),
		"List every dragon species with its main numbers (play one: tools/run.sh -- --dragon=<id>)")


## The `scales` command: turns scales on or off on every dragon drawn here,
## or tells how many triangles they add.
static func scales(main: Main, a: PackedStringArray) -> String:
	if a.size() >= 1 and (a[0] == "on" or a[0] == "off"):
		DragonMeshBuilder.scales_enabled = a[0] == "on"
		for m in main.get_tree().get_nodes_in_group(DragonModel.GROUP):
			(m as DragonModel).rebuild()
	var models := main.get_tree().get_nodes_in_group(DragonModel.GROUP).size()
	var def := main.dragon.def if main.dragon != null else DragonDef.new()
	var parts := DragonMeshBuilder.build_parts(DragonRig.new(def), def, {}, true)
	var plain: int = int(parts["plain_vertices"]) / 3
	var near := DragonMeshBuilder.scale_triangles(parts)
	var mid := DragonMeshBuilder.mid_scale_triangles(parts)
	return "Scales %s on %d dragon(s). Your dragon: %d triangles near (%d of them small scales), %d at middle distance (%d bigger scales, from about %.0f m at 1920 px wide), %d far (from about %.0f m)" % [
			"on" if DragonMeshBuilder.scales_enabled else "off", models, plain + near, near, plain + mid, mid,
			DragonMeshBuilder.mid_lod_key(def) * 1920.0 / 1.5, plain, DragonMeshBuilder.scale_lod_key(def) * 1920.0 / 1.5]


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


## The `circle` command: puts the dragon on (or off) a circle round the
## nearest castle (or round where it is, with no castle within 3 km).
static func circle(main: Main, a: PackedStringArray) -> String:
	var d := main.dragon
	if a.size() >= 1 and a[0] == "off":
		d.autopilot = null
		return "Autopilot off"
	var num := func(i: int, fallback: float) -> float:
		return a[i].to_float() if a.size() > i and a[i].is_valid_float() else fallback
	var site := main.world.castle_sites().nearest(d.global_position, 3000.0)
	var centre := site.centre if site != null else d.global_position
	var flight := CircleFlight.new(centre, num.call(1, 110.0), num.call(0, 12.0), num.call(2, 25.0))
	if site != null:
		flight.floor_y = site.base
	d.autopilot = flight
	return "Circling %s at %.0f m/s, %.0f m out, %.0f m up (`circle off` to stop)" % [
			site.id if site != null else "here", flight.speed, flight.radius, flight.height]

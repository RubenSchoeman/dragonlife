class_name HumanCommands
extends RefCounted
## Debug console commands for humans (server only: the server runs them).
## See docs/design/humans.md.

## Humans spawned this near a castle's middle (m) belong to it.
const CASTLE_RANGE := 100.0


static func register(session: Session) -> void:
	DebugConsole.register("human", func(a: PackedStringArray) -> String:
		var fauna := session.fauna
		if fauna.sim == null or session.local_dragon == null:
			return "Only the server can spawn humans (and it needs a local dragon)"
		if a.is_empty() or HumanDef.by_id(StringName(a[0])) == null:
			return "usage: human <%s> [count] [distance]" % "|".join(ContentRegistry.ids("humans"))
		var def := HumanDef.by_id(StringName(a[0]))
		var count := clampi(a[1].to_int(), 1, 30) if a.size() >= 2 and a[1].is_valid_int() else 1
		var dist := clampf(a[2].to_float(), 2.0, 300.0) if a.size() >= 3 and a[2].is_valid_float() else 10.0
		var d := session.local_dragon
		var centre := d.global_position + d.motion.forward() * dist
		var group := fauna.sim.new_group()
		# Near a castle they belong to it (patrol its courtyard, share its alarm).
		var castle := session.world.castle_sites().nearest(centre, CASTLE_RANGE)
		for i in count:
			var angle := float(i) * 2.4
			var p := centre + Vector3(cos(angle), 0.0, sin(angle)) * 1.5 * sqrt(float(i))
			# Facing the dragon.
			var c := fauna.spawn(def, randf_range(def.scale_min, def.scale_max), p, group, d.motion.yaw + PI)
			if castle != null:
				c.castle = castle.id
		return "%d %s %.0f m in front of you%s" % [count, def.display_name, dist, (", of castle %s" % castle.id) if castle != null else ""],
		"human <role> [count] [distance]: put humans in front of the dragon, facing it (server)")

	DebugConsole.register("humans", func(_a: PackedStringArray) -> String:
		var fauna := session.fauna
		if fauna.sim == null:
			return "The server runs the humans"
		var here := session.local_dragon.global_position if session.local_dragon != null else Vector3.ZERO
		var list: Array = []
		for c: Creature in fauna.sim.creatures.values():
			if c.def is HumanDef:
				list.append(c)
		list.sort_custom(func(x: Creature, y: Creature) -> bool: return x.position.distance_to(here) < y.position.distance_to(here))
		var lines := PackedStringArray(["%d humans" % list.size()])
		for c: Creature in list.slice(0, 15):
			lines.append("  %s, %.0f m" % [c.describe(), c.position.distance_to(here)])
		return "\n".join(lines),
		"humans: the nearest humans with their state and health (server)")

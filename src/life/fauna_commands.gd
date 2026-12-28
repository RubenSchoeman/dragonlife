class_name FaunaCommands
extends RefCounted
## Debug console commands for animals (server only: the server runs them).


static func register(session: Session) -> void:
	DebugConsole.register("spawn", func(a: PackedStringArray) -> String:
		var fauna := session.fauna
		if fauna.sim == null or session.local_body == null:
			return "Only the server can spawn animals (and it needs a local body)"
		if a.is_empty() or not ContentRegistry.has("fauna", StringName(a[0])):
			return "usage: spawn <%s> [count] [distance]" % "|".join(ContentRegistry.ids("fauna"))
		var def := ContentRegistry.get_def("fauna", StringName(a[0])) as FaunaDef
		var count := clampi(a[1].to_int(), 1, 50) if a.size() >= 2 and a[1].is_valid_int() else 1
		var dist := clampf(a[2].to_float(), 2.0, 500.0) if a.size() >= 3 and a[2].is_valid_float() else 12.0
		var d := session.local_body
		var yaw := d.heading()
		var centre := d.global_position + Vector3(-sin(yaw), 0.0, -cos(yaw)) * dist
		var group := fauna.sim.new_group()
		for i in count:
			var angle := float(i) * 2.4
			var p := centre + Vector3(cos(angle), 0.0, sin(angle)) * def.group_radius * 0.3 * sqrt(float(i))
			if def.behaviour == FaunaDef.FISH:
				p.y = TerrainShape.SEA_LEVEL - def.swim_depth_min - 0.5
			fauna.spawn(def, randf_range(def.scale_min, def.scale_max), p, group, yaw)
		return "%d %s %.0f m in front of you" % [count, def.display_name, dist],
		"spawn <fauna> [count] [distance]: put animals in front of you (server)")

	DebugConsole.register("down", func(a: PackedStringArray) -> String:
		var fauna := session.fauna
		if fauna.sim == null:
			return "Only the server runs animals"
		if a.is_empty() or not a[0].is_valid_int():
			return "usage: down <id> [seconds]"
		var c := fauna.sim.get_creature(a[0].to_int())
		if c == null:
			return "No creature #%s" % a[0]
		var seconds := a[1].to_float() if a.size() >= 2 and a[1].is_valid_float() else 2.0
		if not fauna.sim.throw_rider(c, seconds):
			c.effects.knock_down(seconds)
		return "#%d knocked down for %.1f s" % [c.id, seconds],
		"down <id> [seconds]: knock a creature down (a rider is thrown off), as a wing gust does (server; default 2 s)")

	DebugConsole.register("creatures", func(_a: PackedStringArray) -> String:
		var fauna := session.fauna
		if fauna.sim == null:
			return "%d animals known here (the server runs them)" % fauna.known.size()
		var here := session.local_dragon.global_position if session.local_dragon != null else Vector3.ZERO
		var list: Array = fauna.sim.creatures.values()
		list.sort_custom(func(x: Creature, y: Creature) -> bool: return x.position.distance_to(here) < y.position.distance_to(here))
		var lines := PackedStringArray()
		for c: Creature in list.slice(0, 15):
			lines.append("%s, %.0f m" % [c.describe(), c.position.distance_to(here)])
		return "No animals" if lines.is_empty() else "\n".join(lines),
		"List the nearest animals with their state and health")

	DebugConsole.register("catclimb", func(a: PackedStringArray) -> String:
		var fauna := session.fauna
		if fauna.sim == null or session.local_body == null:
			return "Only the server runs animals (and it needs a local body)"
		var here := session.local_body.global_position
		var cat: Creature = null
		for c: Creature in fauna.sim.creatures.values():
			if c.def.climbs_trees and c.is_alive() and (cat == null or c.position.distance_to(here) < cat.position.distance_to(here)):
				cat = c
		if cat == null:
			return "No cat that climbs (spawn leopard)"
		if not a.is_empty() and a[0] == "down":
			CatClimb.climb_down(cat)
			return "%s: down" % cat.describe()
		var tree := {}
		if not a.is_empty() and a[0] == "ancient":
			var site := session.world.ancient_trees().nearest(cat.position, 2000.0)
			if site == null:
				return "No ancient tree within 2 km of the cat"
			tree = fauna.sim.terrain.grounded(CatClimb.ancient_tree(site, cat.position, 0.0))
		else:
			tree = fauna.sim.terrain.rest_tree(cat.position)
		if tree.is_empty():
			return "No tree near the cat"
		CatClimb.leave(cat)
		CatClimb.go_rest(cat, tree)
		cat.timer = 600.0  # time to walk there, however far
		cat.full = maxf(cat.full, 600.0)
		var foot: Vector3 = tree["foot"]
		return "%s goes to the %s tree %.0f m off" % [cat.describe(), "ancient" if tree["site"] != null else "plain", cat.position.distance_to(foot)],
		"catclimb [ancient|down]: the nearest cat goes to rest up the nearest tree (or the nearest ancient tree), or comes down (server)")

	DebugConsole.register("fauna", func(a: PackedStringArray) -> String:
		var fauna := session.fauna
		if fauna.sim == null:
			return "Only the server runs animals"
		if a.size() >= 1 and (a[0] == "on" or a[0] == "off"):
			fauna.spawning = a[0] == "on"
			return "Spawning %s" % a[0]
		var census := fauna.sim.census()
		var parts := PackedStringArray()
		for id: StringName in census:
			parts.append("%s %d" % [id, census[id]])
		return "%d animals: %s. %d spawn cells active. Spawning %s. Slowest tick %.2f ms." % [fauna.sim.creatures.size(), ", ".join(parts),
				fauna.spawner.active.size(), "on" if fauna.spawning else "off", fauna.max_tick_usec / 1000.0],
		"fauna [on|off]: count the animals; switch spawning on or off (server)")

	DebugConsole.register("corpse", func(a: PackedStringArray) -> String:
		var fauna := session.fauna
		if fauna.sim == null or session.local_dragon == null:
			return "Only the server can make corpses (and it needs a local dragon)"
		if a.is_empty() or not ContentRegistry.has("fauna", StringName(a[0])):
			return "usage: corpse <%s> [scale] [rot seconds]" % "|".join(ContentRegistry.ids("fauna"))
		var def := ContentRegistry.get_def("fauna", StringName(a[0])) as FaunaDef
		var size := clampf(a[1].to_float(), 0.1, 10.0) if a.size() >= 2 and a[1].is_valid_float() else 1.0
		var d := session.local_dragon
		var p := d.mouth() + d.motion.forward() * (1.0 + def.length * size * 0.5)
		var ground := session.world.ground_below(p + Vector3.UP * 3.0)
		p.y = ground if not is_nan(ground) else p.y - 0.5
		var item := fauna.make_corpse(def, size, p)
		if item == null:
			return "%s has no known meat" % def.display_name
		if a.size() >= 3 and a[2].is_valid_float():
			item.rot_at = session.world.clock.seconds + maxf(a[2].to_float(), 0.0)
		return "A dead %s in front of you: %.0f food, rots in %.0f s (hold F to eat, Mouse 1 to carry)" % [def.display_name,
				item.total_food(), item.rot_at - session.world.clock.seconds],
		"corpse <fauna> [scale] [rot seconds]: put a dead animal in front of the dragon (server)")

	DebugConsole.register("killall", func(_a: PackedStringArray) -> String:
		var fauna := session.fauna
		if fauna.sim == null:
			return "Only the server runs animals"
		var n := fauna.sim.creatures.size()
		for id: int in fauna.sim.creatures.keys():
			fauna.remove(id)
		return "Removed %d animals (no corpses)" % n,
		"Remove every animal (server)")

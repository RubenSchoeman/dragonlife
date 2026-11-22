class_name HumanCommands
extends RefCounted
## Debug console commands for humans (server only: the server runs them).
## See docs/design/humans.md.

## Humans spawned this near a castle's middle (m) belong to it.
const CASTLE_RANGE := 100.0


static func register(session: Session) -> void:
	DebugConsole.register("weapon", func(a: PackedStringArray) -> String:
		var h := session.local_body as HumanBody
		if h == null:
			return "Only a human carries weapons"
		if a.is_empty():
			var ids := PackedStringArray()
			for w in h.hand.weapons:
				ids.append(String(w.id))
			return "%s (carries %s)" % [Hud.weapon_line(h), ", ".join(ids)]
		if a[0] == "next":
			h.weapon_intents.append({"do": "switch", "index": h.hand.index + 1})
			return "Next weapon"
		if not session.weapons.switch_to(h, StringName(a[0])):
			return "usage: weapon [next|<%s>]" % "|".join(h.hand.weapons.map(func(w: WeaponDef) -> String: return String(w.id)))
		return "Takes up the %s" % a[0],
		"weapon [next|<id>]: what a human holds, or take up another weapon")

	DebugConsole.register("ride", func(a: PackedStringArray) -> String:
		var h := session.local_body as HumanBody
		var player: NetPlayer = session.players.get(session.multiplayer.get_unique_id())
		if h == null or player == null or not session.is_server():
			return "Only a human on the server rides"
		var what := a[0] if not a.is_empty() else ""
		match what:
			"":
				return Hud.ride_line(h) if h.is_mounted() else "On foot"
			"on":
				return "Riding already" if h.is_mounted() else session.rides.mount_nearest(player)
			"off":
				return session.rides.dismount(player)
			"horse":
				var kinds := RideRules.kinds()
				if kinds.is_empty() or session.fauna.sim == null:
					return "No rideable animals"
				var def := kinds[0]
				var side := Vector3(cos(h.motion.yaw), 0.0, -sin(h.motion.yaw)) * 2.0
				var c := session.fauna.spawn(def, 1.0, h.global_position + side, session.fauna.sim.new_group(), h.motion.yaw)
				c.tame = true
				return "A tame %s (#%d) beside you" % [def.id, c.id]
			"hurt":
				if not h.is_mounted() or a.size() < 2 or not a[1].is_valid_float():
					return "usage: ride hurt <amount> (while riding)"
				session.rides.hurt_horse(player, a[1].to_float())
				return Hud.ride_line(h) if h.is_mounted() else "The horse died; thrown off"
		return "usage: ride [on|off|horse|hurt <n>]",
		"ride [on|off|horse|hurt <n>]: what a human rides; get on the nearest tame horse or off; a tame horse beside you; hurt the horse")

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

	DebugConsole.register("rider", func(a: PackedStringArray) -> String:
		var fauna := session.fauna
		if fauna.sim == null or session.local_dragon == null:
			return "Only the server can spawn riders (and it needs a local dragon)"
		if a.is_empty() or HumanDef.by_id(StringName(a[0])) == null:
			return "usage: rider <%s> [count] [distance]" % "|".join(ContentRegistry.ids("humans"))
		var def := HumanDef.by_id(StringName(a[0]))
		var horse_def := FaunaDef.find(def.mount_fauna)
		if horse_def == null:
			return "No mount '%s' for %s" % [def.mount_fauna, def.id]
		var count := clampi(a[1].to_int(), 1, 20) if a.size() >= 2 and a[1].is_valid_int() else 1
		var dist := clampf(a[2].to_float(), 4.0, 400.0) if a.size() >= 3 and a[2].is_valid_float() else 30.0
		var d := session.local_dragon
		var centre := d.global_position + d.motion.forward() * dist
		var group := fauna.sim.new_group()
		var castle := session.world.castle_sites().nearest(centre, CASTLE_RANGE)
		for i in count:
			var angle := float(i) * 2.4
			var p := centre + Vector3(cos(angle), 0.0, sin(angle)) * 3.5 * sqrt(float(i))
			var horse := fauna.spawn(horse_def, randf_range(horse_def.scale_min, horse_def.scale_max), p, 0, d.motion.yaw + PI)
			var c := fauna.spawn(def, randf_range(def.scale_min, def.scale_max), p, group, d.motion.yaw + PI)
			if castle != null:
				c.castle = castle.id
			fauna.sim.mount(c, horse)
		return "%d mounted %s %.0f m in front of you%s" % [count, def.display_name, dist, (", of castle %s" % castle.id) if castle != null else ""],
		"rider <role> [count] [distance]: put humans on horses in front of the dragon, facing it (server)")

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

	DebugConsole.register("siege", func(a: PackedStringArray) -> String:
		var fauna := session.fauna
		if fauna.sim == null or session.local_dragon == null:
			return "The server runs the siege engines (and it needs a local dragon)"
		var here := session.local_dragon.global_position
		var list: Array = []
		for c: Creature in fauna.sim.creatures.values():
			if c.def is SiegeDef:
				list.append(c)
		list.sort_custom(func(x: Creature, y: Creature) -> bool: return x.position.distance_to(here) < y.position.distance_to(here))
		if list.is_empty():
			return "No siege engines about (the big `castle` style has two catapults; see `castles`)"
		var nearest: Creature = list[0]
		var what := a[0] if not a.is_empty() else ""
		if what == "break":
			fauna.damage(nearest.id, nearest.health + 1.0, -session.local_dragon.net_id, true)
			return "Broke %s" % nearest.describe()
		if what == "nocrew":
			var n := 0
			for c: Creature in fauna.sim.creatures.values():
				if c.post_of == nearest.id:
					fauna.damage(c.id, 1.0e6)
					n += 1
			return "Killed the %d crew of %s" % [n, nearest.describe()]
		var lines := PackedStringArray(["%d siege engines" % list.size()])
		for c: Creature in list.slice(0, 8):
			var crew := 0
			for o: Creature in fauna.sim.creatures.values():
				if o.post_of == c.id:
					crew += 1
			lines.append("  %s, crew %d, %.0f m, next throw in %.1f s" % [c.describe(), crew, c.position.distance_to(here), c.attack_cooldown])
		return "\n".join(lines),
		"siege [break|nocrew]: the nearest siege engines with their crews; break the nearest, or kill its crew (server)")

	DebugConsole.register("garrison", func(a: PackedStringArray) -> String:
		var fauna := session.fauna
		if fauna.garrisons == null:
			# A client: what the server told about the nearest castle.
			var me := session.local_dragon.global_position if session.local_dragon != null else Vector3.ZERO
			var near := session.world.castle_sites().nearest(me) if session.world != null else null
			if near == null:
				return "No castle near"
			var rec: Dictionary = session.entities.castles.get(near.id, {})
			return "%s %s: %s (from the server; the server runs the garrisons)" % [near.def.id, near.id,
					rec.get("garrison", "not told yet (full)") if not rec.is_empty() else "not told yet (full)"]
		var g := fauna.garrisons
		var args := Array(a)
		if not args.is_empty() and (args[0] == "on" or args[0] == "off"):
			g.enabled = args[0] == "on"
			return "Garrisons %s" % ("spawn near players" if g.enabled else "off (no new ones spawn)")
		var action := ""
		if not args.is_empty() and (args[0] == "fill" or args[0] == "empty"):
			action = args.pop_front()
		var here := session.local_dragon.global_position if session.local_dragon != null else Vector3.ZERO
		var site: CastleSite = null
		if not args.is_empty():
			site = g.find(StringName(args[0]))
			if site == null:
				return "No castle %s (see `castles`)" % args[0]
		else:
			site = session.world.castle_sites().nearest(here)
		if site == null:
			return "No castle near"
		match action:
			"fill":
				g.fill(site)
			"empty":
				g.empty(site)
		var lines := PackedStringArray([
			"%s %s, %.0f m: %s; %d live (%s)" % [site.def.id, site.id, CastleSites.flat(site.centre, here),
					g.garrison_of(site).describe(), g.live_of(site.id).size(), g.garrison_of(site).state_name() if not g.garrison_of(site).is_held() else ("held, regrowing %d a day" % g.garrison_of(site).groups() if g.garrison_of(site).regrowing() else "held")],
			"  all castles: %d live humans of %d at most; spawning %s" % [g.live_count(), GarrisonService.CAP, "on" if g.enabled else "off"]])
		return "\n".join(lines),
		"garrison [fill|empty] [id] | garrison on|off: a castle's humans (default the nearest); fill or empty it; switch garrisons on or off (server)")


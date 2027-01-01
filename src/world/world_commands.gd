class_name WorldCommands
extends RefCounted
## Debug console commands for the world. `get_subject` returns whatever the
## player controls (dragon or free camera); `teleport` moves it to a position.


static func register(world: World, get_subject: Callable, teleport: Callable) -> void:
	DebugConsole.register("where", func(_a: PackedStringArray) -> String:
		var p: Vector3 = (get_subject.call() as Node3D).global_position
		var biome := world.biome_at(p.x, p.z)
		return "pos %.0f %.0f %.0f  ground %.1f  biome %s  seed %d" % [
				p.x, p.y, p.z, world.shape.height_at(p.x, p.z), biome.id if biome != null else &"?", world.world_seed],
		"Show position, ground height, biome and seed")

	DebugConsole.register("tp", func(a: PackedStringArray) -> String:
		if a.size() < 2 or not a[0].is_valid_float() or not a[1].is_valid_float():
			return "usage: tp <x> <z>"
		var x := a[0].to_float()
		var z := a[1].to_float()
		teleport.call(Vector3(x, maxf(world.shape.height_at(x, z), TerrainShape.SEA_LEVEL) + 30.0, z))
		return "Moved to %.0f %.0f" % [x, z],
		"tp <x> <z>: move 30 m above the ground at x, z")

	DebugConsole.register("cave", func(a: PackedStringArray) -> String:
		var here: Vector3 = (get_subject.call() as Node3D).global_position
		var from := Vector2(here.x, here.z)
		var sub := a[0] if a.size() >= 1 else "find"
		if sub == "find":
			var out := PackedStringArray()
			for k: int in CaveFinder.NAMES:
				var p := CaveFinder.find(world.shape, from, k)
				out.append("%s: %s" % [CaveFinder.NAMES[k], "none within 1500 m" if p == Vector3.INF else
						"%.0f %.0f %.0f (%.0f m away, %.0f m down)" % [p.x, p.y, p.z, Vector2(p.x, p.z).distance_to(from), world.shape.height_at(p.x, p.z) - p.y]])
			var at := CaveFinder.kind_at(world.shape, here)
			out.append("here: %s" % (CaveFinder.NAMES[at] if at >= 0 else "not in a cave"))
			if world.cave_sense != null:
				out.append("camera: " + world.cave_sense.describe())
			return "\n".join(out)
		if sub == "go":
			var kind := CaveFinder.kind_of(a[1] if a.size() >= 2 else "cavern")
			if kind < 0:
				return "usage: cave go [cavern|tunnel|noodle]"
			var p := CaveFinder.find(world.shape, from, kind)
			if p == Vector3.INF:
				return "No %s within 1500 m" % CaveFinder.NAMES[kind]
			teleport.call(p)
			return "Moved into a %s at %.0f %.0f %.0f" % [CaveFinder.NAMES[kind], p.x, p.y, p.z]
		if sub == "decor":
			var layer := world.cave_decor
			if layer == null:
				return "No cave decor is drawn here (headless)"
			if a.size() >= 2 and a[1] in ["on", "off"]:
				layer.enabled = a[1] == "on"
			return "Cave decor %s: %d cells, %d pieces, %d crystal lights" % [
					"on" if layer.enabled else "off", layer.cell_count(), layer.piece_count(), layer.lit_count()]
		return "usage: cave [find | go [cavern|tunnel|noodle] | decor [on|off]]",
		"cave [find | go [cavern|tunnel|noodle] | decor [on|off]]: the nearest cave of each kind, go into one, or the stalactites and crystals")

	DebugConsole.register("tree", func(a: PackedStringArray) -> String:
		var here: Vector3 = (get_subject.call() as Node3D).global_position
		var site := _tree(world, here, a[0] if a.size() >= 1 else "nearest")
		if site == null:
			return "No ancient tree within %.0f m" % TREE_LOOK
		var top := site.crown_point()
		return "%s: %s (%s) foot %.0f %.0f %.0f, crown floor %.0f m up (y %.0f), reach %.0f m; %.0f m away%s" % [
				site.id, site.def.display_name, site.biome, site.foot.x, site.foot.y, site.foot.z,
				site.shape.crown_floor(), top.y, site.shape.reach, site.flat_distance(here),
				", you are in its crown" if site.in_crown(here) else ""],
		"tree [id|nearest]: the nearest ancient tree (or that one): kind, where, crown height, distance")

	DebugConsole.register("tptree", func(a: PackedStringArray) -> String:
		var args := Array(a)
		var place := "crown"
		if not args.is_empty() and args[-1] in ["crown", "foot", "above"]:
			place = args.pop_back()
		var here: Vector3 = (get_subject.call() as Node3D).global_position
		var site := _tree(world, here, args[0] if not args.is_empty() else "nearest")
		if site == null:
			return "usage: tptree [id|nearest] [crown|foot|above] (no ancient tree within %.0f m)" % TREE_LOOK
		var pos := tree_place(world, site, place)
		teleport.call(pos)
		return "Moved to the %s of %s (%.0f %.0f %.0f)" % [place, site.id, pos.x, pos.y, pos.z],
		"tptree [id|nearest] [crown|foot|above]: go to an ancient tree (default: the nearest one's crown)")

	DebugConsole.register("trees", func(a: PackedStringArray) -> String:
		var layer := world.flora_layer
		if layer == null:
			return "No plants are drawn here (headless)"
		if a.size() >= 2 and a[0] == "range" and a[1].is_valid_float():
			layer.set_tree_distance(clampf(a[1].to_float(), 64.0, 8192.0))
		elif a.size() >= 2 and a[0] == "leaves" and a[1].is_valid_float():
			layer.set_leaf_distance(clampf(a[1].to_float(), 0.0, 8192.0))
		elif not a.is_empty() and a[0] != "stats":
			return "usage: trees [stats | range <m> | leaves <m>]"
		var st := layer.tier_stats(1)
		return "Trees to %.0f m, leaves to %.0f m: %d cells (%d close, %d full, %d thin, %d sparse, %d bare), %d multimeshes, %d trees (near plants: %d)%s" % [
				layer.tree_distance(), layer.leaf_distance(), st.cells, st.levels[0], st.levels[1], st.levels[2], st.levels[3], st.levels[4], st.nodes, st.plants, layer.tier_stats(0).plants,
				"" if layer.is_settled() else ", still loading"],
		"trees [stats | range <m> | leaves <m>]: how far trees are drawn, how far they have leaves, and how many (range, leaves: this run only, not saved)")

	DebugConsole.register("findbiome", func(a: PackedStringArray) -> String:
		if a.size() < 1 or world.biomes.get_by_id(StringName(a[0])) == null:
			var ids := PackedStringArray()
			for def in world.biomes.all():
				ids.append(def.id)
			return "usage: findbiome <%s>" % "|".join(ids)
		var p: Vector3 = (get_subject.call() as Node3D).global_position
		var spot := world.biomes.find(world.shape, StringName(a[0]), Vector2(p.x, p.z))
		if spot == Vector2.INF:
			return "No %s within 12 km" % a[0]
		return DebugConsole.execute("tp %f %f" % [spot.x, spot.y]),
		"findbiome <id>: move to the nearest place in that biome")

	DebugConsole.register("weather", func(a: PackedStringArray) -> String:
		var w := world.weather
		var now := world.clock.seconds
		var args := Array(a)
		var first: String = args[0] if not args.is_empty() else ""
		match first:
			"":
				var m := w.mix_at(now)
				var here := "; " + world.weather_layer.stats() if world.weather_layer != null else ""
				return "Weather %s%s: cover x%.2f, overcast %.2f, rain %.2f, sun x%.2f%s" % [w.current_id(now),
						" (set from the console)" if w.is_overridden(now) else " (on its own)", m.cover, m.overcast, m.rain, m.sun, here]
			"list":
				var names := PackedStringArray()
				for d in w.defs():
					names.append(String(d.id))
				return "Weather kinds: " + ", ".join(names)
			"auto":
				w.clear_override(now)
				return "The weather runs on its own again (now %s)" % w.spell_def(w.spell_index(now)).id
		var id := StringName(first)
		if w.get_def(id) == null:
			return "Unknown weather '%s' (weather list)" % first
		var for_hours := INF
		var blend := -1.0
		for extra: String in args.slice(1):
			if extra == "now":
				blend = 0.0
			elif extra.is_valid_float():
				for_hours = maxf(extra.to_float(), 0.1)
			else:
				return "usage: weather <kind> [hours] [now]"
		w.set_override(id, now, for_hours, blend)
		return "Weather %s%s%s" % [id, " for %.1f h" % for_hours if for_hours != INF else " until `weather auto`",
				", at once" if blend == 0.0 else ""],
		"weather [<kind> [hours] [now] | auto | list]: show or set the weather (clear, fair, cloudy, overcast, rain)")

	DebugConsole.register("fog", func(a: PackedStringArray) -> String:
		var f := world.fog
		match a[0] if a.size() >= 1 else "":
			"":
				pass
			"auto":
				f.set_forced(-1.0, false)
			"everywhere":
				f.set_forced(1.0, true)
			var x:
				if not x.is_valid_float():
					return "usage: fog [<0..1> | everywhere | auto]"
				f.set_forced(clampf(x.to_float(), 0.0, 1.0), f.everywhere)
		var feet: Vector3 = (get_subject.call() as Node3D).global_position
		return f.describe(feet) + ("; " + world.forest_fog.stats() if world.forest_fog != null else ""),
		"fog [<0..1> | everywhere | auto]: show or set the fog in the woods (everywhere: on open land too; auto: nights after rain)")

	DebugConsole.register("clouds", func(a: PackedStringArray) -> String:
		var c := world.cloud_layer
		if c == null:
			return "No clouds here (no renderer)"
		var here: Vector3 = (get_subject.call() as Node3D).global_position
		match a[0] if a.size() >= 1 else "stats":
			"on", "off":
				c.set_enabled(a[0] == "on")
				return "Clouds " + a[0]
			"cover":
				if a.size() < 2 or not a[1].is_valid_float():
					return "usage: clouds cover <x> (1 = normal, 0 = clear)"
				c.field.cover_scale = maxf(0.0, a[1].to_float())
				c.rebuild()
				return "Cloud cover x%.2f" % c.field.cover_scale
			"near":
				var s := c.nearest(here, StringName(a[1]) if a.size() >= 2 else &"")
				if s == null:
					return "No such cloud in range"
				var p := c.to_world(s.center)
				return "%s at %.0f %.0f %.0f (base), %.0f m wide, top %.0f m, %.0f m away" % [s.def.id, p.x, p.y, p.z,
						s.width, s.top(), Vector2(p.x - here.x, p.z - here.z).length()]
			"stats":
				return c.stats() + ("; inside a cloud %.2f" % c.inside_at(here))
			"spawn":
				var count := int(a[1]) if a.size() >= 2 and a[1].is_valid_int() else 20
				var kind := StringName(a[2]) if a.size() >= 3 else &"cumulus"
				var radius := a[3].to_float() if a.size() >= 4 and a[3].is_valid_float() else 5000.0
				if count < 1 or count > 2000:
					return "usage: clouds spawn [count 1..2000] [kind] [radius m]"
				if c.spawn(count, kind, here, radius) == 0:
					return "Unknown cloud kind '%s'" % kind
				return "Spawning %d %s within %.0f m (%d spawned in all); `clouds bench` to measure" % [
						count, kind, radius, c.extra_count()]
			"clear":
				return "Removed %d spawned clouds" % c.clear_extra()
			"bench":
				var secs := a[1].to_float() if a.size() >= 2 and a[1].is_valid_float() else 5.0
				if not c.start_bench(secs):
					return "A bench is already running"
				return "Measuring %.0f s with clouds, then %.0f s without (keep the camera still)%s" % [secs, secs,
						"; waiting for %d spawned clouds to be built first" % c.extra_waiting() if c.extra_waiting() > 0 else ""]
		return "usage: clouds [on | off | stats | cover <x> | near [kind] | spawn [n] [kind] [radius] | clear | bench [s]]",
		"clouds [on | off | stats | cover <x> | near [kind] | spawn [n] [kind] [radius] | clear | bench [s]]: the clouds and their shadows; spawn extra ones round you and measure the frame cost")

	DebugConsole.register("grass", func(a: PackedStringArray) -> String:
		var g := world.grass_layer
		if g == null:
			return "No grass here (no renderer)"
		var cmd := a[0] if a.size() >= 1 else "stats"
		match cmd:
			"on", "off":
				g.set_enabled(cmd == "on")
			"range":
				if a.size() < 2 or not a[1].is_valid_float():
					return "usage: grass range <m> (at most %.0f)" % GrassLayer.MAX_RANGE
				g.set_draw_range(a[1].to_float())
			"stats":
				pass
			_:
				return "usage: grass [on | off | stats | range <m>]"
		var p: Vector3 = (get_subject.call() as Node3D).global_position
		var dens := g.map.density_at(p.x, p.z)
		return "%s; density here %s" % [g.stats(), "%.2f" % dens if dens >= 0.0 else "not ready"],
		"grass [on | off | stats | range <m>]: the grass round the camera (forest; long grass on the plains)")

	DebugConsole.register("time", func(a: PackedStringArray) -> String:
		if a.size() >= 1 and a[0].is_valid_float():
			world.clock.set_hour(a[0].to_float())
		return "Day %d, %05.2f h" % [world.clock.day(), world.clock.hour()],
		"time [hour]: show the time, or move forward to that hour (0-24)")

	DebugConsole.register("timescale", func(a: PackedStringArray) -> String:
		if a.size() >= 1 and a[0].is_valid_float():
			world.clock.time_scale = maxf(a[0].to_float(), 0.0)
		return "Time scale %.2f" % world.clock.time_scale,
		"timescale [x]: show or set how fast time passes (1 = normal, 0 = frozen)")


## How far `tree` and `tptree` look for the nearest ancient tree (m).
const TREE_LOOK := 8000.0


static func _tree(world: World, here: Vector3, which: String) -> AncientTreeSite:
	if which == "nearest":
		return world.ancient_trees().nearest(here, TREE_LOOK)
	return world.ancient_trees().by_id(StringName(which))


## Where `tptree` puts you: on the crown floor beside the trunk's axis, on
## the ground just outside the roots, or 60 m over the top.
static func tree_place(world: World, site: AncientTreeSite, place: String) -> Vector3:
	match place:
		"foot":
			var out := site.to_world(Vector3(site.def.root_reach + site.def.root_radius + 8.0, 0.0, 0.0))
			out.y = world.shape.height_at(out.x, out.z) + 2.0
			return out
		"above":
			return site.to_world(Vector3(0.0, site.shape.bounds.end.y + 60.0, 0.0))
	return site.to_world(site.shape.floor_point() + Vector3.UP * 2.0)

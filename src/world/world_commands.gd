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

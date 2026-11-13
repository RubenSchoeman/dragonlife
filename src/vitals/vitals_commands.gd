class_name VitalsCommands
extends RefCounted
## Debug console commands for vitals (health, food, water, stamina, energy).
## They act on the local player's dragon; changing vitals is server only.


static func register(session: Session) -> void:
	DebugConsole.register("vitals", func(_a: PackedStringArray) -> String:
		var v := session.local_vitals()
		return "no local dragon" if v == null else v.describe(),
		"Show the player's health, food, water, stamina and energy")

	DebugConsole.register("setvital", func(a: PackedStringArray) -> String:
		var v := _server_vitals(session)
		if v == null:
			return "Only the server can change vitals (and it needs a local dragon)"
		if a.size() < 2 or v.stat(a[0]) == null or not a[1].is_valid_float():
			return "usage: setvital <%s> <value>" % "|".join(Vitals.STATS)
		v.stat(a[0]).set_value(a[1].to_float())
		if a[0] == "stamina":
			v.exhausted = v.stamina.is_empty() or (v.exhausted and v.stamina.fraction() < v.def.exhaustion_recover)
		return v.describe(),
		"setvital <stat> <value>: set one of the player's vitals (server)")

	DebugConsole.register("hurt", func(a: PackedStringArray) -> String:
		var v := _server_vitals(session)
		if v == null:
			return "Only the server can hurt dragons (and it needs a local dragon)"
		if a.size() < 1 or not a[0].is_valid_float() or a[0].to_float() < 0.0:
			return "usage: hurt <amount>"
		var lost := v.damage(a[0].to_float(), session.settings.effective())
		return "Lost %.1f health. %s" % [lost, v.describe()],
		"hurt <amount>: damage the player's dragon (times damage_taken; server)")

	DebugConsole.register("kill", func(_a: PackedStringArray) -> String:
		var v := _server_vitals(session)
		if v == null:
			return "Only the server can kill dragons (and it needs a local dragon)"
		if v.dead:
			return "Already dead"
		v.damage(v.health.max_value * 1000.0, session.settings.effective())
		if not v.dead:
			return "Creative mode: the dragon cannot die"
		return "Dead. A new life starts in %d s (or type respawn)" % int(Session.RESPAWN_SECONDS),
		"Kill the player's dragon (server)")

	DebugConsole.register("respawn", func(_a: PackedStringArray) -> String:
		if _server_vitals(session) == null:
			return "Only the server can respawn dragons (and it needs a local dragon)"
		session.respawn_player(session.multiplayer.get_unique_id())
		return "A new life: %s" % LifeCommands.describe(session.local_dragon, session),
		"Start the player's next life now (new egg in the nest, or --start stage), full vitals (server)")

	DebugConsole.register("food", func(a: PackedStringArray) -> String:
		if not session.is_server() or session.local_dragon == null:
			return "Only the server can make food (and it needs a local dragon)"
		var food_id := a[0] if a.size() >= 1 else "meat"
		var def := FoodDef.load_by_id(StringName(food_id))
		if def == null:
			return "Unknown food %s (known: %s)" % [food_id, ", ".join(FoodDef.all_ids())]
		var count := clampi(a[1].to_int(), 1, 50) if a.size() >= 2 and a[1].is_valid_int() else 1
		var d := session.local_dragon
		for i in count:
			# In front of the mouth, further rows for more.
			var side := Vector3(cos(d.motion.yaw), 0.0, -sin(d.motion.yaw)) * (float(i % 5) - 2.0) * 1.2 * float(count > 1)
			var p := d.mouth() + d.motion.forward() * (0.5 + 1.5 * float(i / 5)) + side
			var ground := session.world.ground_below(p + Vector3.UP * 3.0)
			p.y = (ground if not is_nan(ground) else p.y - 0.5) + def.size * 0.25
			session.spawn_food(def, p)
		return "%d %s in front of you (hold F to eat)" % [count, def.display_name],
		"food [type] [count]: put food in front of the dragon (server)")


## The local player's real vitals, or null on a client.
static func _server_vitals(session: Session) -> Vitals:
	if not session.is_server():
		return null
	return session.local_vitals()

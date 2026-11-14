class_name PartCommands
extends RefCounted
## Console commands for dragon parts. See docs/design/npc_dragons.md
## "Dragon parts".


static func register(session: Session) -> void:
	DebugConsole.register("parts", func(_a: PackedStringArray) -> String:
		return PartCommands.describe(session),
		"parts: what the nearest dead dragon still holds, the loose parts about, and what you carry")

	DebugConsole.register("part", func(a: PackedStringArray) -> String:
		var d := session.local_dragon
		if d == null or not session.is_server():
			return "Only the server can make dragon parts (and it needs a local dragon)"
		if a.is_empty() or not PartDef.exists(StringName(a[0])):
			return "usage: part <%s> [%s] [size]" % ["|".join(ContentRegistry.ids("parts")), "|".join(ContentRegistry.ids("dragons"))]
		var species := DragonDef.load_by_id(StringName(a[1])) if a.size() >= 2 and DragonDef.exists(StringName(a[1])) else d.def
		var size := clampf(a[2].to_float(), 0.2, 2.0) if a.size() >= 3 and a[2].is_valid_float() else 1.0
		var item := session.make_part(PartDef.load_by_id(StringName(a[0])), species, session.combat.ground_below(d.mouth()), size, d.motion.yaw)
		return "A %s at your mouth (%.1f kg; Mouse 1 to carry)" % [item.label(), item.mass()],
		"part <id> [species] [size]: put a loose dragon part at your dragon's mouth (server)")

	DebugConsole.register("thing", func(a: PackedStringArray) -> String:
		var d := session.local_dragon
		if d == null or not session.is_server():
			return "Only the server can make things (and it needs a local dragon)"
		if a.is_empty() or not ThingDef.exists(StringName(a[0])):
			return "usage: thing <%s>" % "|".join(ContentRegistry.ids("things"))
		var item := session.make_thing(ThingDef.load_by_id(StringName(a[0])), session.combat.ground_below(d.mouth()), d.motion.yaw)
		return "A %s at your mouth (%.1f kg; Mouse 1 to carry)" % [item.label(), item.mass()],
		"thing <id>: put a loose thing (dry grass, a stick) at your dragon's mouth (server)")


static func describe(session: Session) -> String:
	var d := session.local_dragon
	if d == null or session.world == null:
		return "No dragon"
	var lines := PackedStringArray()
	var carried := session.world.items.carried_by(d.net_id)
	lines.append("carrying: %s" % (carried.label() if carried != null else "nothing"))
	var body: FoodItem = null
	var loose := 0
	for item: FoodItem in session.world.items.items.values():
		if item.is_part() and item.carried_by == 0:
			loose += 1
		elif item.dragon_type != &"" and (body == null or item.position.distance_to(d.global_position) < body.position.distance_to(d.global_position)):
			body = item
	if body == null:
		lines.append("no dead dragon near")
	else:
		var held := PackedStringArray()
		for id: Variant in body.parts:
			held.append("%s %d" % [id, int(body.parts[id])])
		lines.append("dead %s dragon %.0f m away holds: %s" % [body.dragon_type, body.position.distance_to(d.global_position),
				", ".join(held) if PartRules.count(body.parts) > 0 else "nothing"])
	lines.append("loose parts known here: %d" % loose)
	var player: NetPlayer = session.players.get(session.multiplayer.get_unique_id())
	if player != null:
		lines.append("torn off by you: %d (last bite: %s)" % [player.parts_torn, player.last_bite])
	return "\n".join(lines)

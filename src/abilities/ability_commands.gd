class_name AbilityCommands
extends RefCounted
## Debug console commands for dragon abilities.


static func register(session: Session) -> void:
	DebugConsole.register("ability", func(a: PackedStringArray) -> String:
		var d := session.local_dragon
		if d == null:
			return "no local dragon"
		if a.size() >= 1:
			if not session.is_server():
				return "Only the server can change abilities"
			var ab := AbilityDef.load_by_id(StringName(a[0]))
			if ab == null:
				return "Unknown ability %s (known: %s)" % [a[0], ", ".join(ContentRegistry.ids("abilities"))]
			d.ability = ab
		return AbilityCommands.describe_local(session),
		"ability [id]: show the dragon's ability and bar; with an id, use that ability instead (server, for testing)")

	DebugConsole.register("hybrid", func(a: PackedStringArray) -> String:
		return AbilityCommands._hybrid(session, a),
		"hybrid [element [element]]: show the dragon's elements; with one or two elements (fire, water, ice, earth), make it that (a hybrid of two: steam, magma, lightning, hail, mud, crystal; server, for testing)")

	DebugConsole.register("dragoncorpse", func(a: PackedStringArray) -> String:
		var d := session.local_dragon
		if d == null or not session.is_server():
			return "Only the server can make dead dragons (and it needs a local dragon)"
		if a.is_empty() or not DragonDef.exists(StringName(a[0])):
			return "usage: dragoncorpse <%s> [size] [rot seconds]" % "|".join(ContentRegistry.ids("dragons"))
		var def := DragonDef.load_by_id(StringName(a[0]))
		var size := clampf(a[1].to_float(), 0.2, 2.0) if a.size() >= 2 and a[1].is_valid_float() else 1.0
		# Lying across in front of the mouth, its belly toward the dragon.
		var p := d.mouth() + d.motion.forward() * (def.body_radius * 2.0 * size + 0.5)
		var ground := session.world.ground_below(p + Vector3.UP * 3.0)
		p.y = ground if not is_nan(ground) else p.y - 0.5
		var item := session.make_dragon_corpse(def, p, d.motion.yaw + PI * 0.5, size)
		if item == null:
			return "No dragon_meat food"
		if a.size() >= 3 and a[2].is_valid_float():
			item.rot_at = session.world.clock.seconds + maxf(a[2].to_float(), 0.0)
		var energy := d.def.energy_for_item(item) * item.portions
		return "A dead %s dragon in front of you: %.0f food, %.0f energy for you, rots in %.0f s (hold F to eat)" % [def.id,
				item.total_food(), energy, item.rot_at - session.world.clock.seconds],
		"dragoncorpse <type> [size] [rot seconds]: put a dead dragon in front of yours (server); its own species gets energy from it")

	DebugConsole.register("missile", func(a: PackedStringArray) -> String:
		var d := session.local_dragon
		if d == null or not session.is_server():
			return "Only the server can shoot missiles (and it needs a local dragon)"
		var ab := AbilityDef.load_by_id(StringName(a[0])) if a.size() >= 1 else null
		if ab == null or ab.kind != &"projectile":
			return "usage: missile <arrow|catapult_stone|...> [distance] [height]"
		var dist := clampf(a[1].to_float(), 2.0, 400.0) if a.size() >= 2 and a[1].is_valid_float() else 40.0
		var from := d.global_position + d.motion.forward() * dist
		var height := clampf(a[2].to_float(), 0.0, 100.0) if a.size() >= 3 and a[2].is_valid_float() else 8.0
		from.y = maxf(session.world.shape.height_at(from.x, from.z), from.y) + height
		var to := CombatRules.dragon_centre(d.def, d.global_position)
		var p := session.abilities.fire_from(ab, from, AbilityRules.lob_velocity(ab, from, to))
		return "A %s shot at you from %.0f m, %.0f m up (shot %d)" % [ab.id, dist, height, p.id],
		"missile <ability> [distance] [height]: a shot at your dragon from that far in front and that high over the ground (8 m, a wall top), on the low arc (server; humans' and catapults' missiles hurt only dragons)")

	DebugConsole.register("effect", func(a: PackedStringArray) -> String:
		return AbilityCommands.effect(session, a),
		"effect <burn|wet|frozen|slowed|down|clear> [seconds]: puts a status on your own body (burn and wet are the server's; frozen and slowed your dragon's; down your human's)")

	DebugConsole.register("abilities", func(_a: PackedStringArray) -> String:
		return AbilityCommands.describe_all(),
		"List every ability with its cost and reach")


## The `effect` command: a status on the local player's body.
static func effect(session: Session, a: PackedStringArray) -> String:
	if session == null or session.local_body == null:
		return "No body"
	var what := a[0] if a.size() > 0 else ""
	var seconds := float(a[1]) if a.size() > 1 else 5.0
	var d := session.local_dragon
	var player: NetPlayer = session.players.get(session.multiplayer.get_unique_id())
	match what:
		"burn", "wet":
			if player == null:
				return "Burning and wet are the server's"
			if what == "burn":
				player.effects.ignite(1.0, seconds)
			else:
				player.effects.soak(seconds)
		"frozen", "slowed":
			if d == null:
				return "Only a dragon is slowed"
			d.effects.slow(0.5, seconds, what == "frozen")
		"down":
			var h := session.local_body as HumanBody
			if h == null:
				return "Only a human is knocked down (dragons are pushed)"
			h.motion.knock_down(seconds)
			if player != null:
				player.effects.knock_down(seconds)
		"clear":
			if player != null:
				player.effects.clear()
			if d != null:
				d.effects.clear()
		_:
			return "effect <burn|wet|frozen|slowed|down|clear> [seconds]"
	var parts := PackedStringArray()
	if player != null and not player.effects.describe().is_empty():
		parts.append(player.effects.describe())
	if d != null and not d.effects.describe().is_empty():
		parts.append(d.effects.describe())
	return "; ".join(parts) if not parts.is_empty() else "No effects"


static func describe_local(session: Session) -> String:
	var d := session.local_dragon
	var ab := d.ability
	var text := "%s: %s; bar %.1f/%.0f" % [d.def.id, "no ability" if ab == null else String(ab.id), d.vitals.energy.value, d.vitals.energy.max_value]
	var player: NetPlayer = session.players.get(session.multiplayer.get_unique_id())
	if player != null:
		text += "; breathed %.1f s, shots %d (last: %s); hits %d (last: %s); boosted digs %d" % [player.breath_seconds, player.shots,
				player.last_shot if player.last_shot != "" else "-", player.ability_hits,
				player.last_ability_hit if player.last_ability_hit != "" else "-", player.boosted_digs]
		var fx := player.effects.describe()
		if not fx.is_empty():
			text += "; " + fx
	var own := d.effects.describe()
	if not own.is_empty():
		text += "; " + own
	if session.is_server() and not session.abilities.stats.is_empty():
		text += "\nworld: %s" % [session.abilities.stats]
	return text


static func describe(ab: AbilityDef) -> String:
	if ab.is_breath():
		return "%s (%s): breath %.0f m ±%.0f°, %.0f/s from the bar, %.0f damage/s, %s" % [
				ab.id, ab.display_name, ab.reach, rad_to_deg(ab.cone_angle), ab.energy_per_second, ab.damage_per_second, ab.effect]
	return "%s (%s): shot at %.0f m/s, %.0f from the bar, every %.1f s, %.0f damage, crater %.1f m, dig boost x%.1f" % [
			ab.id, ab.display_name, ab.speed, ab.energy_per_use, ab.cooldown, ab.damage, ab.crater_radius, ab.dig_boost]


static func describe_all() -> String:
	var lines := PackedStringArray()
	for ab: AbilityDef in ContentRegistry.all("abilities"):
		lines.append(describe(ab))
	return "\n".join(lines)


static func _hybrid(session: Session, a: PackedStringArray) -> String:
	var d := session.local_dragon
	if d == null:
		return "no local dragon"
	if not a.is_empty():
		if not session.is_server():
			return "Only the server can change elements"
		var known := {}
		for sp: DragonDef in ContentRegistry.all("dragons"):
			known[sp.element_id()] = true
		for e in a:
			if not known.has(StringName(e)):
				return "Unknown element %s (known: %s)" % [e, ", ".join(known.keys())]
		var els := LineageRules.combine(StringName(a[0]), StringName(a[1] if a.size() > 1 else a[0]))
		session.set_dragon_kind(d, d.species, els)
	return "%s: elements %s, ability %s" % [HybridRules.name_of(d.species, d.elements), ", ".join(LineageRules.write(d.elements)),
			d.ability.display_name if d.ability != null else "none"]

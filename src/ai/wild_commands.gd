class_name WildCommands
extends RefCounted
## Debug console commands for wild dragons (server only: the server runs them).


static func register(session: Session) -> void:
	DebugConsole.register("wild", func(a: PackedStringArray) -> String:
		var service := session.wild
		if not session.is_server() or session.world == null:
			return "Only the server knows about wild dragons"
		var d := session.local_dragon
		if a.is_empty():
			return _list(session)
		match a[0]:
			"on", "off":
				service.enabled = a[0] == "on"
				return "Wild dragons are %s" % ("on (those with a lair within %.0f m of a player come within a second)" % Territories.SPAWN_RADIUS if service.enabled else "off")
			"patrol":
				for w: WildDragon in service.wild.values():
					w.brain.patrol_now()
				return "%d wild dragons start a round of their territory" % service.wild.size()
			"hungry", "thirsty":
				for w: WildDragon in service.wild.values():
					if a[0] == "hungry":
						w.brain.hungry_now()
					else:
						w.brain.thirsty_now()
				return "%d wild dragons are %s now (%s)" % [service.wild.size(), a[0],
						"they hunt an animal or eat a corpse within %.0f m, inside their territory" % WildDragonService.PREY_RANGE if a[0] == "hungry" else "they go to the nearest water within %.0f m of the lair" % WildDragonService.WATER_RANGE]
			"calm", "fierce":
				service.aggressive = a[0] == "fierce"
				return "Wild dragons %s" % ("warn, attack or flee from other dragons by their size" if service.aggressive else "take no notice of other dragons")
			"go":
				if d == null:
					return "wild go needs a local dragon"
				var t := _nearest_living(session, d.global_position)
				if t == null:
					return "No territory within 4 km"
				session.teleport_local(t.lair + Vector3(30.0, 1.5, 0.0))
				return "Moved 30 m from the lair of a wild %s" % t.describe()
		var def := DragonDef.load_by_id(StringName(a[0]))
		if def == null or d == null:
			return "usage: wild [<%s> [%s] | patrol | hungry | thirsty | calm | fierce | go | on | off] (needs a local dragon)" % ["|".join(ContentRegistry.ids("dragons")), "|".join(LifeCommands.stage_ids())]
		var stage := GrowthRules.by_id(StringName(a[1])) if a.size() >= 2 else GrowthRules.adult(GrowthRules.stages())
		if stage == null or stage.id == &"egg":
			return "Unknown stage %s (known: %s; not an egg)" % [a[1], ", ".join(LifeCommands.stage_ids())]
		var w := service.spawn_at(def, stage, d.global_position)
		return "A wild %s %s lives here now (dragon %d, health %.0f): its lair is where you stand; `wild patrol` sends it round" % [
				def.id, stage.id, w.dragon.net_id, w.dragon.vitals.health.max_value],
		"wild [<species> [stage] | patrol | hungry | thirsty | calm | fierce | go | on | off]: list wild dragons; make one with its lair here; send all on a round; make all hungry or thirsty; make them take no notice of dragons, or notice them again; go to the nearest lair (server)")


## The wild dragons in the game, and the nearest territory from the seed.
static func _list(session: Session) -> String:
	var service := session.wild
	var lines := PackedStringArray()
	for w: WildDragon in service.wild.values():
		lines.append(w.describe())
	if lines.is_empty():
		lines.append("No wild dragons%s" % ("" if service.enabled else " (switched off)"))
	var d := session.local_dragon
	if d != null:
		var t := service.map().nearest(d.global_position)
		if t == null:
			lines.append("No territory within 4 km")
		else:
			lines.append("Nearest territory: %s, %.0f m from you%s" % [t.describe(), Territories.flat(t.lair, d.global_position),
					" (its dragon was killed)" if service.is_dead(t.cell) else ""])
	return "\n".join(lines)


## The nearest territory whose dragon is alive (or not yet brought in).
static func _nearest_living(session: Session, from: Vector3) -> Territory:
	var service := session.wild
	var map := service.map()
	var home := Territories.cell_of(from)
	var best: Territory = null
	var best_dist := 4000.0
	var reach := int(ceil(best_dist / Territories.CELL))
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var t := map.territory_of(home + Vector2i(dx, dz))
			if t != null and not service.is_dead(t.cell) and Territories.flat(t.lair, from) < best_dist:
				best_dist = Territories.flat(t.lair, from)
				best = t
	return best

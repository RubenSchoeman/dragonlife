class_name LifeCommands
extends RefCounted
## Debug console commands for growing up: `age`, `grow`, `egg`, `nest`, `mother`. They act on the
## local player's dragon; changing age is server only.
## See docs/design/life_cycle.md.


static func register(session: Session) -> void:
	DebugConsole.register("age", func(_a: PackedStringArray) -> String:
		var d := session.local_dragon
		if d == null:
			return "no local dragon"
		return describe(d, session),
		"Show the player's age, stage and when it grows next")

	DebugConsole.register("egg", func(_a: PackedStringArray) -> String:
		if session.local_dragon == null or not session.is_server():
			return "Only the server can make an egg (and it needs a local dragon)"
		if not session.make_egg(session.multiplayer.get_unique_id()):
			return "No egg stage in content"
		return describe(session.local_dragon, session),
		"Turn the player into a fresh egg where it stands (server)")

	DebugConsole.register("home", func(_a: PackedStringArray) -> String:
		var d := session.local_dragon
		if d == null:
			return "home needs a local dragon"
		var home := HomeMarker.home_of(d, session.nesting, session.world)
		if home == Vector3.INF:
			return "You have no home: build a nest (hold N) to have one"
		var far := Vector2(home.x - d.global_position.x, home.z - d.global_position.z).length()
		return "Home at (%.0f, %.0f, %.0f), %s away; marker %s, opacity %.2f" % [home.x, home.y, home.z,
				HomeMarker.distance_text(far), "on" if GameOptions.active().home_marker else "off", HomeMarker.alpha(far)],
		"home: where your home (nest) is and how far; the HUD marker shows the way")

	DebugConsole.register("grow", func(a: PackedStringArray) -> String:
		var d := session.local_dragon
		if d == null or not session.is_server():
			return "Only the server can change age (and it needs a local dragon)"
		if a.size() < 1:
			return "usage: grow <%s|days>" % "|".join(stage_ids())
		var days := 0.0
		if a[0].is_valid_float():
			days = a[0].to_float()
		else:
			var stage := GrowthRules.by_id(StringName(a[0]))
			if stage == null:
				return "Unknown stage %s (%s)" % [a[0], ", ".join(stage_ids())]
			days = stage.from_day
		session.set_player_age(session.multiplayer.get_unique_id(), days)
		return describe(d, session),
		"grow <stage|days>: set the player's age (server)")

	DebugConsole.register("nest", func(a: PackedStringArray) -> String:
		if session.world == null:
			return "no world"
		if a.size() > 0 and NestCommands.SUBCOMMANDS.has(a[0]):
			return NestCommands.run(session, a)
		var d := session.local_dragon
		var go := a.has("go")
		var species: DragonDef = d.species if d != null else null
		for arg in a:
			if arg != "go":
				if not DragonDef.exists(StringName(arg)):
					return "Unknown species %s" % arg
				species = DragonDef.load_by_id(StringName(arg))
		if species == null:
			return "usage: nest [species] [go]"
		var p := session.world.nests.ground_of(species)
		if p == Vector3.INF:
			return "%s has no nest within %.0f m of the world centre (its players start at the spawn point)" % [species.id, NestSites.MAX_RADIUS]
		var biome := session.world.biome_at(p.x, p.z)
		var water := NestSites.water_near(session.world.shape, Vector2(p.x, p.z))
		var text := "%s nest at (%.0f, %.0f, %.0f) in %s, water %s" % [species.id, p.x, p.y, p.z, biome.id,
				"%.0f m away" % water.distance_to(Vector2(p.x, p.z)) if water != Vector2.INF else "not near"]
		if d != null:
			text += ", %.0f m from you" % Vector2(p.x - d.global_position.x, p.z - d.global_position.z).length()
		if go:
			session.teleport_local(p + Vector3(0.0, 1.5, NestModel.RING_OUTER + 2.0))
			text += "; moved next to it"
		var mine := session.nesting.nest_of(d.player_name) if d != null else null
		if mine != null:
			text += "\nYour %s" % mine.describe()
		return text,
		"%s: where a species' nest is (go = move next to it); check = the spot you stand on as a nesting place; build, remove, spot (find a good place and go there) are server only" % NestCommands.USAGE)

	DebugConsole.register("mother", func(a: PackedStringArray) -> String:
		var service := session.mothers
		if not session.is_server() or session.world == null:
			return "Only the server knows about mothers"
		if a.has("on") or a.has("off"):
			service.enabled = a.has("on")
			return "Mothers are %s" % ("on (one comes to every nest with young within a second)" if service.enabled else "off")
		if a.has("feed"):
			for m: Guardian in service.mothers.values():
				m.brain.feed_now()
		if service.mothers.is_empty():
			if not service.enabled:
				return "No mothers (switched off)"
			if not service.orphaned_until.is_empty():
				return "No mothers (killed: %s; `mother on` brings a new one)" % ", ".join(service.orphaned_until.keys())
			return "No mothers (no young dragon needs one)"
		var lines := PackedStringArray()
		for m: Guardian in service.mothers.values():
			lines.append(m.describe())
		return "\n".join(lines),
		"mother [feed|on|off]: what the mothers are doing; feed = fetch food now (server)")

	DebugConsole.register("mate", func(a: PackedStringArray) -> String:
		var service := session.mates
		if not session.is_server() or session.world == null:
			return "Only the server knows about mates"
		var d := session.local_dragon
		if d == null:
			return "mate needs a local dragon"
		var nest := session.nesting.nest_of(d.player_name)
		if a.has("settle"):
			if nest == null:
				return "You have no nest"
			for w: WildDragon in session.wild.wild.values():
				if w.brain.mate == d.net_id:
					service.settle(w, nest)
					break
		var m := service.mate_of(d.player_name)
		if a.has("fetch") and m != null:
			m.brain.fetch_now()
		if m != null:
			return m.describe()
		if nest != null and nest.has_mate():
			return "Your %s mate is at your nest, out of the game (nobody near)" % nest.mate.get("species", "")
		var me: NetPlayer = session.players.get(d.owner_peer)
		if me != null and service.has_mate(me):
			return "A wild dragon follows you; it settles within %.0f m of your nest" % MateService.SETTLE_RANGE
		return "You have no mate (court a wild adult of your species: `court`)"
		,
		"mate [settle|fetch]: your mate; settle = the wild dragon following you settles at your nest now; fetch = it fetches food now (server)")

	DebugConsole.register("young", func(a: PackedStringArray) -> String:
		return _young(session, a),
		"young [lay | age <days> [id] | hungry | cold]: the eggs and young of your nest; lay = an egg now (no rules); age = set their age; hungry = the hatched ones empty; cold = the eggs nearly cold (server)")

	DebugConsole.register("bloodline", func(a: PackedStringArray) -> String:
		return _bloodline(session, a),
		"bloodline [<generation>]: your generation and who you would live on as if you died (server); a number sets the generation")

static func _bloodline(session: Session, a: PackedStringArray) -> String:
	if not session.is_server() or session.world == null:
		return "Only the server knows about lines"
	var player: NetPlayer = session.players.get(session.multiplayer.get_unique_id())
	if player == null:
		return "bloodline needs a local dragon"
	if a.size() > 0:
		if not a[0].is_valid_int():
			return "usage: bloodline [<generation>]"
		player.generation = maxi(a[0].to_int(), BloodlineRules.FIRST)
	var text := "Generation %d. " % player.generation
	var h := session.brood.heir_of(player.player_name, player.dragon.species.id)
	if h.is_empty():
		var n := session.nesting.nest_of(player.player_name)
		var nest_fate := ""
		if n != null:
			nest_fate = " and your nest stays with %s" % n.other_of(player.player_name) if n.has_partner() else " and your nest is given up"
		return text + "No young: if you die your line ends%s" % nest_fate
	var rec: Dictionary = h["rec"]
	var stage := GrowthRules.stage_for(float(rec.get("age", 0.0)))
	return text + "If you die you live on as your %s %d (day %.2f)" % [stage.id, int(rec["id"]), float(rec.get("age", 0.0))]


static func _young(session: Session, a: PackedStringArray) -> String:
	var service := session.brood
	if not session.is_server() or session.world == null:
		return "Only the server knows about young"
	var d := session.local_dragon
	if d == null:
		return "young needs a local dragon"
	var n := session.nesting.nest_of(d.player_name)
	if n == null:
		return "You have no nest"
	if a.size() > 0:
		match a[0]:
			"lay":
				service.lay(n)
			"age":
				if a.size() < 2 or not a[1].is_valid_float():
					return "usage: young age <days> [id]"
				for y in service.of_nest(n.id):
					if a.size() < 3 or y.young_id == a[2].to_int():
						service.set_age(y, a[1].to_float())
			"hungry":
				for y in service.of_nest(n.id):
					if not y.dragon.is_egg():
						y.brain.hunger = 1.0
			"cold":
				for rec in n.young:
					if GrowthRules.stage_for(float(rec.get("age", 0.0))).is_egg:
						rec["warmth"] = 0.1
			_:
				return "usage: young [lay | age <days> [id] | hungry | cold]"
	if n.young.is_empty():
		return "Your nest holds no eggs or young (%d raised)" % n.raised
	var lines := PackedStringArray(["Your nest: %s; %d raised; clutch of day %.1f (%d laid)" % [n.describe_young(), n.raised, n.clutch_day, n.clutch_laid]])
	for rec in n.young:
		var y: NestYoung = service.young.get("%d:%d" % [n.id, int(rec["id"])])
		if y != null:
			lines.append(y.describe(rec))
		else:
			lines.append("%d: day %.2f, out of the game (nobody near)" % [int(rec["id"]), float(rec.get("age", 0.0))])
	return "\n".join(lines)


static func stage_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for s in GrowthRules.stages():
		out.append(String(s.id))
	return out


## "fire hatchling, day 1.2 (size 0.30); juvenile on day 2.0 (in 16 min)".
static func describe(d: Dragon, session: Session) -> String:
	var text := "%s %s, day %.2f (size %.2f, health %.0f, speed %.1f m/s run, flies: %s)" % [d.species.id, d.stage.id,
			d.age_days, d.size(), d.def.max_health, d.def.run_speed, "yes" if d.stage.can_fly else "no"]
	var next := GrowthRules.next_stage(d.stage)
	if next == null:
		return text + "; fully grown"
	var clock := session.world.clock
	var left := GrowthRules.seconds_until(d.age_days, next.from_day, clock.rate(), session.settings.growth_speed, clock.day_length)
	var verb := "hatches" if d.is_egg() else "%s" % next.id
	return text + "; %s on day %.1f (in %s)" % [verb, next.from_day, "never (growth stopped)" if is_inf(left) else "%d min %02d s" % [int(left) / 60, int(left) % 60]]

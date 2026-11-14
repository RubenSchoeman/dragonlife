class_name NestCommands
extends RefCounted
## The `nest` debug command's parts about built nests: `nest check`, `build`,
## `list`, `remove`, `spot` (the species' own nest stays in LifeCommands).
## See docs/design/nesting.md.

const SUBCOMMANDS: Array[String] = ["check", "build", "list", "remove", "spot", "give", "status", "pair", "leave"]
const USAGE := "nest [species] [go] | nest check [species] | nest build | nest list | nest remove | nest spot [metres away] | nest give <material> [n] | nest status | nest pair <player> | nest leave"
## `nest spot` tries places this far apart (m), out to this far.
const SPOT_STEP := 16.0
const SPOT_RADIUS := 3000.0
## Radius of the hollow it digs for species that want shelter (m).
const PIT_RADIUS := 3.5


static func run(session: Session, a: PackedStringArray) -> String:
	var d := session.local_dragon
	var service := session.nesting
	match a[0]:
		"list":
			if service.nests.is_empty():
				return "No nests built"
			var lines := PackedStringArray()
			for n: BuiltNest in service.nests.values():
				lines.append(n.describe())
			return "\n".join(lines)
		"check":
			if d == null:
				return "no local dragon"
			var species := d.species
			if a.size() > 1:
				if not DragonDef.exists(StringName(a[1])):
					return "Unknown species %s" % a[1]
				species = DragonDef.load_by_id(StringName(a[1]))
			var def := NestDef.of(species.id)
			if def == null:
				return "%s builds no nests (no file in content/nests)" % species.id
			var s := service.survey(def, d.global_position)
			var text := NestRules.describe(NestRules.report(def, species, s))
			text.append("(%s: biome %s, temperature %.2f, %d %% enclosed, %.1f m down, water %s)" % [species.id, s.biome, s.temperature,
					roundi(s.enclosure * 100.0), s.depth, "none found" if is_inf(s.water) else "%.0f m" % s.water])
			return "\n".join(text)
		"status":
			var mine := service.nest_of(d.player_name) if d != null else null
			return "\n".join(service.status(mine)) if mine != null else "You have no nest"
	if d == null or not session.is_server():
		return "Only the server can do that (and it needs a local dragon)"
	var me := session.multiplayer.get_unique_id()
	match a[0]:
		"give":
			var n := service.nest_of(d.player_name)
			if n == null:
				return "You have no nest"
			var def := NestDef.of(n.species)
			if a.size() < 2 or def == null:
				return "usage: nest give <%s> [n]" % "|".join(def.materials.keys() if def != null else [])
			var material := StringName(a[1])
			var count := clampi(a[2].to_int(), 1, 100) if a.size() > 2 and a[2].is_valid_int() else 1
			var took := service.give(n, material, count)
			if took == 0:
				return "Your nest wants no (more) %s" % material
			return "Your nest took %d %s: comfort %d %%, quality %d %%" % [took, material, roundi(n.comfort() * 100.0), roundi(n.worth() * 100.0)]
		"build":
			return "\n".join(service.try_build(me))
		"pair":
			# Pairs with another player at once, as if both had displayed
			# (the rules still apply but for the distances).
			if a.size() < 2:
				return "usage: nest pair <player>"
			var other: NetPlayer = null
			for p: NetPlayer in session.players.values():
				if p.player_name == a[1] and p.peer_id != me:
					other = p
			if other == null:
				return "No player %s here" % a[1]
			return "\n".join(session.courtship.try_pair(session.players[me], other, true))
		"leave":
			var n := service.nest_of(d.player_name)
			if n == null or not n.has_partner():
				return "You share no nest"
			var keeper := n.other_of(d.player_name)
			service.leave(d.player_name)
			service.tell_family(keeper, PackedStringArray(["%s left the pair: the nest is yours alone." % d.player_name]))
			return "You left the pair: the nest stays with %s" % keeper
		"remove":
			var n := service.nest_of(d.player_name)
			if n == null:
				return "You have no nest"
			service.remove(n.id)
			return "Removed %s" % n.describe()
		"spot":
			var def := NestDef.of(d.species.id)
			if def == null:
				return "%s builds no nests" % d.species.id
			var away := a[1].to_float() if a.size() > 1 and a[1].is_valid_float() else 0.0
			var spot := find_spot(session, d.species, def, Vector2(d.global_position.x, d.global_position.z), away)
			if spot.is_empty():
				return "No place for a %s nest within %.0f m" % [d.species.id, SPOT_RADIUS]
			var floor_at: Vector3 = spot["floor"]
			session.teleport_local(floor_at + Vector3.UP * 0.6)
			var report := NestRules.describe(NestRules.report(def, d.species, service.survey(def, floor_at)))
			return "Moved to (%.0f, %.0f, %.0f)%s. %s" % [floor_at.x, floor_at.y, floor_at.z,
					", in a hollow dug %d m deep" % spot["dug"] if spot["dug"] > 0 else "", report[report.size() - 1]]
	return "usage: " + USAGE


## A place that suits `def`, the nearest to `from` (x, z) at least `away`
## m off: {"floor": Vector3, "dug": int (metres; 0 = nothing dug)}, or
## empty. For a species that wants shelter or depth a hollow is dug there
## (server).
static func find_spot(session: Session, species: DragonDef, def: NestDef, from: Vector2, away: float = 0.0) -> Dictionary:
	var world := session.world
	var wants_pit := def.enclosure_min > 0.0 or def.depth_min > 0.0
	var pit_depth := ceili(maxf(def.depth_min + 5.0, 9.0)) if wants_pit else 0
	var biomes := NestRules.wanted_biomes(def, species)
	for ring in range(ceili(away / SPOT_STEP), int(SPOT_RADIUS / SPOT_STEP) + 1):
		for p in TerrainShape._ring_points(ring):
			var pos := from + Vector2(p) * SPOT_STEP
			var v := world.shape.sample(pos.x, pos.y)
			var h := v[0]
			if h < TerrainShape.SEA_LEVEL + NestSites.MIN_HEIGHT + pit_depth or v[4] > 0.05:
				continue
			var biome := world.biomes.classify(v[0], v[1], v[2], v[3])
			if biome == null or (not biomes.is_empty() and not biomes.has(biome.id)):
				continue
			if NestSites.bump(world.shape, pos, h) > NestSites.MAX_BUMP:
				continue
			var top := Vector3(pos.x, h, pos.y)
			if session.nesting.spacing_refusal(top, session.local_dragon.player_name if session.local_dragon != null else "") != "":
				continue
			var good := true
			for line in NestRules.report(def, species, session.nesting.survey(def, top)):
				if float(line["score"]) < 1.0 and (not wants_pit or not ["Shelter", "Depth"].has(line["name"])):
					good = false
			if not good:
				continue
			if not wants_pit:
				return {"floor": top, "dug": 0}
			var y := h - 1.0
			while y > h - pit_depth + PIT_RADIUS - 0.01:
				session.dig_at(DigOp.remove_sphere(Vector3(pos.x, y, pos.y), PIT_RADIUS))
				y -= 2.0
			session.dig_at(DigOp.remove_sphere(Vector3(pos.x, h - pit_depth + PIT_RADIUS, pos.y), PIT_RADIUS))
			return {"floor": Vector3(pos.x, h - pit_depth, pos.y), "dug": pit_depth}
	return {}
